//! Motor de áudio. Independente do Flutter: recebe comandos e emite eventos
//! por callback. A camada `api` só adapta isso para o flutter_rust_bridge.

pub mod analysis;
pub mod analysis_worker;
pub mod automix;
pub mod deck;
pub mod decoder;
pub mod mixer;
pub mod recommend;
pub mod output;
pub mod resample;
pub mod spectrum;

#[cfg(target_os = "linux")]
mod bluetooth;
#[cfg(any(target_os = "linux", target_os = "windows", target_os = "macos"))]
mod desktop;

use std::collections::{HashMap, HashSet};
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Arc, OnceLock};
use std::time::{Duration, Instant};

use anyhow::{anyhow, Result};
use parking_lot::Mutex;

use crate::stream::{fnv1a64, Download, DownloadManager};
use analysis::{Analyzer, BeatModel, TrackAnalysis};
use analysis_worker::{AnalysisJob, AnalysisWorker};
use automix::{AutomixSettings, MixPlan, TempoMap};
use deck::{spawn_deck, DeckShared, DeckSource, Handoff, ProducerParams};
use decoder::Decoder;
use mixer::{AutomixExec, Mixer, MixerCmd, MixerEvent, MixerShared, Transition};
use output::Output;

pub use mixer::{VinylSpin, VINYL_MEMORY_MAX_BYTES};
pub use output::DeviceInfo;

#[derive(Clone, Debug)]
pub struct EngineConfig {
    pub cache_dir: PathBuf,
    pub cache_limit_bytes: u64,
    pub device_id: Option<String>,
    /// Nome D-Bus (MPRIS) / identificador do app.
    pub app_id: String,
    pub app_name: String,
    pub media_controls: bool,
    /// Pasta dos modelos de análise (beat_this_small.onnx, mel_spectrogram.onnx…).
    pub model_dir: Option<PathBuf>,
}

#[derive(Clone, Debug, Default)]
pub struct TrackRequest {
    /// Identificador único da entrada na fila (o Dart decide; volta nos eventos).
    pub id: String,
    pub url: String,
    pub cache_key: Option<String>,
    pub format_hint: Option<String>,
    pub duration_ms: Option<u64>,
    pub gain_db: f32,
    pub peak: Option<f32>,
    pub title: String,
    pub artist: String,
    pub album: String,
    pub cover_url: Option<String>,
    pub cover_key: Option<String>,
    /// Identidade da música para o cache de análise (independe da qualidade do stream).
    pub analysis_key: Option<String>,
    /// Análise pronta no servidor (tentada antes da local).
    pub analysis_url: Option<String>,
    /// O mesmo áudio convertido pelo servidor para um formato que o motor lê:
    /// tocado quando o original não abre (ver [`open_track`]).
    pub fallback: Option<AudioSource>,
}

/// Onde está um áudio e como ele se chama no cache.
#[derive(Clone, Debug, Default)]
pub struct AudioSource {
    pub url: String,
    pub cache_key: Option<String>,
    pub format_hint: Option<String>,
}

impl TrackRequest {
    fn source(&self) -> AudioSource {
        AudioSource { url: self.url.clone(), cache_key: self.cache_key.clone(), format_hint: self.format_hint.clone() }
    }
}

/// Chaves (do cache) de originais que o motor já viu que não sabe ler, nesta
/// sessão: o seek, a repetição e a análise vão direto para a conversão do
/// servidor, sem baixar e testar o original de novo.
fn undecodable() -> &'static Mutex<HashSet<String>> {
    static SET: OnceLock<Mutex<HashSet<String>>> = OnceLock::new();
    SET.get_or_init(|| Mutex::new(HashSet::new()))
}

fn cache_key_of(src: &AudioSource) -> String {
    src.cache_key.clone().unwrap_or_else(|| format!("url:{}", src.url))
}

/// Abre uma faixa para decodificar. Se o motor não lê o formato do original
/// (erro [`decoder::Unsupported`]) e há `fallback`, toca a conversão do
/// servidor. `on_download` recebe o download que acabou valendo.
pub(crate) fn open_track(
    downloads: &DownloadManager,
    primary: &AudioSource,
    fallback: Option<&AudioSource>,
    cancel: &Arc<AtomicBool>,
    mut on_download: impl FnMut(Option<Arc<Download>>),
) -> Result<Decoder> {
    let key = cache_key_of(primary);
    let skip_primary = fallback.is_some() && undecodable().lock().contains(&key);
    if !skip_primary {
        let opened = downloads.open(primary.cache_key.as_deref(), &primary.url, cancel.clone())?;
        on_download(opened.download.clone());
        let r = Decoder::open_file(opened.source, primary.format_hint.as_deref(), opened.content_type.as_deref(), opened.path.as_deref());
        match (r, fallback) {
            (Err(e), Some(_)) if decoder::is_unsupported(&e) => {
                log::info!("{key}: {e:#}; tocando a conversão do servidor");
                undecodable().lock().insert(key.clone());
                // O original não serve para tocar: não precisa terminar de baixar.
                downloads.abandon(&key);
            }
            (r, _) => return r,
        }
    }
    let fb = fallback.ok_or_else(|| anyhow!("sem conversão do servidor"))?;
    let opened = downloads.open(fb.cache_key.as_deref(), &fb.url, cancel.clone())?;
    on_download(opened.download.clone());
    Decoder::open_file(opened.source, fb.format_hint.as_deref(), opened.content_type.as_deref(), opened.path.as_deref())
}

#[derive(Clone, Copy, Debug)]
pub enum TransitionRequest {
    Gapless,
    Crossfade { ms: u32 },
    Cut,
    /// Transição DJ: analisa as duas faixas e planeja; enquanto não dá, usa um crossfade.
    Automix,
    /// Faixas seguidas de um álbum: sem pausa (reserva) e, com as análises,
    /// mixa só se o álbum não for contínuo (há silêncio entre as faixas).
    AutomixAlbum,
}

impl TransitionRequest {
    fn is_automix(&self) -> bool {
        matches!(self, Self::Automix | Self::AutomixAlbum)
    }
}

#[derive(Clone, Debug)]
pub enum MediaAction {
    Play,
    Pause,
    Toggle,
    Next,
    Previous,
    Stop,
    SeekTo(u64),
    SeekBy(i64),
    SetVolume(f64),
    Raise,
    Quit,
}

#[derive(Clone, Debug)]
pub enum EngineEvent {
    TrackStarted { id: String },
    TrackEnded { id: String, error: Option<String> },
    Position { id: String, position_ms: u64, duration_ms: Option<u64>, buffered: Option<f32> },
    State { playing: bool, buffering: bool, has_track: bool },
    MediaControl(MediaAction),
    DeviceChanged { name: String, sample_rate: u32 },
    Error { message: String },
    /// Análise pronta para uma faixa (id = entrada da fila).
    /// `detail`: por que a batida é ou não confiável (uma linha por grade).
    Analysis { id: String, bpm: Option<f64>, key: Option<String>, camelot: Option<String>, reliable: bool, detail: String },
    /// Transição DJ planejada entre a atual e a próxima.
    MixPlanned { from_id: String, to_id: String, summary: String, beatmatched: bool, starts_in_ms: u64 },
    /// A transição planejada começou agora (dura `duration_ms`).
    MixStarted { from_id: String, to_id: String, summary: String, style: String, duration_ms: u64 },
}

pub type EventCallback = Arc<dyn Fn(EngineEvent) + Send + Sync>;

struct Track {
    req: TrackRequest,
    deck: Arc<DeckShared>,
    download: Arc<Mutex<Option<Arc<Download>>>>,
}

struct Control {
    cmd: rtrb::Producer<MixerCmd>,
    output: Option<Output>,
    /// Saída fechada por estar parado há um tempo: o próximo comando reabre.
    idle_closed: bool,
    /// Quando a saída atual abriu (o vigia dá um tempo para o 1º pedido de som).
    opened_at: Instant,
    device_id: Option<String>,
    rate: u32,
    next_token: u64,
    next: Option<(TrackRequest, TransitionRequest)>,
    volume: f32,
}

struct Inner {
    ctl: Mutex<Control>,
    mixer: Arc<Mutex<Mixer>>,
    mixer_shared: Arc<MixerShared>,
    /// Tamanho (em frames) da memória do disco que já foi mandada ao mixer.
    vinyl_frames: Mutex<usize>,
    /// Segundos de memória que o app pediu. Guardado em segundos porque a
    /// mesma quantidade de frames vale outro tanto de música quando a saída
    /// reabre noutra taxa — e aí a memória precisa ser refeita.
    vinyl_secs: Mutex<f32>,
    downloads: Arc<DownloadManager>,
    tracks: Mutex<HashMap<u64, Track>>,
    callback: Mutex<Option<EventCallback>>,
    stream_failed: Arc<AtomicBool>,
    /// Chegou comando com a saída fechada por inatividade: reabrir já.
    wake_output: AtomicBool,
    running: AtomicBool,
    covers_dir: PathBuf,
    notifications: AtomicBool,
    #[cfg(any(target_os = "linux", target_os = "windows", target_os = "macos"))]
    desktop: Mutex<Option<desktop::Desktop>>,
    /// Faixa atual segundo os eventos do mixer (token).
    current: Mutex<Option<u64>>,
    analysis: Mutex<Option<Arc<AnalysisWorker>>>,
    automix: Mutex<AutomixSettings>,
    /// Plano enviado ao mixer (de, para, plano).
    planned: Mutex<Option<(String, String, MixPlan)>>,
    /// Pedidos avulsos de análise (chave → ids) que esperam resposta, mesmo sem
    /// estar na fila de reprodução (ex.: candidatas do Modo DJ).
    watchers: Mutex<HashMap<String, Vec<String>>>,
    /// Thread de eventos: dorme mais com a música parada, e um comando novo a
    /// acorda na hora (ver `send`).
    events_thread: OnceLock<std::thread::Thread>,
    /// Quando chegou o último comando (ms desde `born`).
    last_cmd_ms: AtomicU64,
    born: Instant,
    /// Última posição mandada ao app: parada, não se repete a mesma 4 vezes por
    /// segundo (o app acordava à toa com a música pausada).
    last_position: Mutex<Option<(String, u64, Option<u64>, Option<f32>)>>,
}

pub struct Engine {
    inner: Arc<Inner>,
}

impl Inner {
    fn open_output(self: &Arc<Self>) -> Result<()> {
        let device_id = self.ctl.lock().device_id.clone();
        // Fecha a saída atual antes de abrir a nova (dois streams disputariam o mixer).
        self.ctl.lock().output = None;
        let out = match output::open(device_id.as_deref(), self.mixer.clone(), self.stream_failed.clone()) {
            Ok(o) => o,
            Err(e) => {
                // O servidor de som pode ter reiniciado: tenta com uma conexão nova.
                output::reset_host();
                output::open(device_id.as_deref(), self.mixer.clone(), self.stream_failed.clone()).map_err(|_| e)?
            }
        };
        self.stream_failed.store(false, Ordering::Relaxed);
        let (name, rate) = (out.device_name.clone(), out.sample_rate);
        let old_rate = {
            let mut ctl = self.ctl.lock();
            let old = ctl.rate;
            ctl.rate = rate;
            ctl.output = Some(out);
            ctl.idle_closed = false;
            ctl.opened_at = Instant::now();
            old
        };
        self.emit(EngineEvent::DeviceChanged { name, sample_rate: rate });
        if old_rate != rate {
            // As faixas carregadas foram convertidas pra taxa antiga: recarrega.
            self.reload_at_current_position();
            // E a memória do disco pode não caber mais a música inteira.
            self.fit_vinyl();
        }
        Ok(())
    }

    /// Se o app segue a saída padrão e ela mudou (ex.: fone Bluetooth conectou), migra.
    fn follow_default_output(self: &Arc<Self>) {
        let (following, current, closed) = {
            let ctl = self.ctl.lock();
            (ctl.device_id.is_none(), ctl.output.as_ref().and_then(|o| o.device_id.clone()), ctl.idle_closed)
        };
        // Fechada por inatividade: a próxima abertura já pega a saída padrão.
        if !following || closed {
            return;
        }
        let Some(default) = output::default_device_id() else { return };
        if current.as_deref() != Some(default.as_str()) {
            if let Err(e) = self.open_output() {
                log::warn!("migrando para a nova saída padrão: {e:#}");
            }
        }
    }

    fn reload_at_current_position(self: &Arc<Self>) {
        let cur = *self.current.lock();
        let Some(token) = cur else { return };
        let (req, pos) = {
            let tracks = self.tracks.lock();
            let Some(t) = tracks.get(&token) else { return };
            (t.req.clone(), t.deck.position_ms())
        };
        self.replace_current(req, pos);
        let next = self.ctl.lock().next.clone();
        if let Some((req, tr)) = next {
            self.set_next(Some(req), tr);
        }
    }

    /// O mixer só lê os comandos quando a saída pede som: com ela fechada por
    /// inatividade, pede para reabrir (a thread de eventos abre na hora).
    /// Garante que a memória do disco cabe os segundos que o app pediu, na
    /// taxa que a saída está agora.
    ///
    /// Chamado pelo app ao abrir a tela do vinil e **de novo quando a saída
    /// reabre noutra taxa**: o buffer sobrevive à troca (ver
    /// `Vinyl::set_rate`), mas os mesmos frames valem menos segundos quando a
    /// taxa sobe, e aí a música inteira não caberia mais.
    fn fit_vinyl(&self) {
        let secs = *self.vinyl_secs.lock();
        if secs <= 0.0 {
            return; // o app nunca pediu memória: nada a fazer
        }
        let (rate, no_mixer) = {
            let m = self.mixer.lock();
            (m.rate() as usize, m.vinyl_frames())
        };
        let teto = VINYL_MEMORY_MAX_BYTES / (2 * std::mem::size_of::<i16>());
        let quer = ((secs.max(1.0) as usize) * rate).min(teto);
        let mut enviado = self.vinyl_frames.lock();
        // O que já foi mandado ainda pode estar na fila: contar os dois, senão
        // dois pedidos seguidos alocam duas vezes.
        if quer > (*enviado).max(no_mixer) {
            *enviado = quer;
            self.send(MixerCmd::VinylMemory(Box::new(vec![0i16; quer * 2])));
        }
    }

    fn send(&self, cmd: MixerCmd) {
        {
            let mut ctl = self.ctl.lock();
            if ctl.cmd.push(cmd).is_err() {
                log::error!("fila de comandos do mixer cheia");
            }
            if ctl.idle_closed {
                self.wake_output.store(true, Ordering::Relaxed);
            }
        }
        // A resposta do mixer (faixa começou, posição nova) chega logo: a
        // thread de eventos volta ao passo curto.
        self.last_cmd_ms.store(self.born.elapsed().as_millis() as u64, Ordering::Relaxed);
        if let Some(t) = self.events_thread.get() {
            t.unpark();
        }
    }

    /// Chegou comando há pouco (a resposta do mixer pode estar a caminho).
    fn recently_commanded(&self) -> bool {
        let now = self.born.elapsed().as_millis() as u64;
        now.saturating_sub(self.last_cmd_ms.load(Ordering::Relaxed)) < 2000
    }

    fn current_deck(&self) -> Option<Arc<DeckShared>> {
        let cur = (*self.current.lock())?;
        self.tracks.lock().get(&cur).map(|t| t.deck.clone())
    }

    /// Troca a atual por uma nova instância (seek/recarga), levando o vínculo gapless junto.
    fn replace_current(&self, req: TrackRequest, position_ms: u64) {
        let old = self.current_deck();
        let src = self.make_deck(req, position_ms, None);
        if let Some(old) = old {
            old.move_successor_to(&src.shared);
        }
        *self.current.lock() = Some(src.shared.token);
        self.send(MixerCmd::ReplaceCurrent(src));
    }

    /// Depois de um seek, uma transição DJ planejada pode ter ficado no passado: replaneja.
    fn replan_after_seek(self: &Arc<Self>) {
        let next = self.ctl.lock().next.clone();
        if let Some((req, t)) = next {
            if t.is_automix() {
                self.set_next(Some(req), t);
            }
        }
    }

    fn make_deck(&self, req: TrackRequest, start_ms: u64, handoff: Option<Arc<Handoff>>) -> Box<DeckSource> {
        self.make_deck_tempo(req, start_ms, handoff, None)
    }

    fn make_deck_tempo(
        &self,
        req: TrackRequest,
        start_ms: u64,
        handoff: Option<Arc<Handoff>>,
        tempo: Option<TempoMap>,
    ) -> Box<DeckSource> {
        let (token, rate) = {
            let mut ctl = self.ctl.lock();
            let t = ctl.next_token;
            ctl.next_token += 1;
            (t, ctl.rate)
        };
        let gain = replay_gain(req.gain_db, req.peak);
        let dl_slot: Arc<Mutex<Option<Arc<Download>>>> = Arc::new(Mutex::new(None));
        let slot = dl_slot.clone();
        let downloads = self.downloads.clone();
        let (primary, fallback) = (req.source(), req.fallback.clone());
        let params = ProducerParams {
            device_rate: rate,
            handoff_in: handoff,
            start_ms,
            duration_hint_ms: req.duration_ms,
            ring_seconds: 2.0,
            tempo,
        };
        let src = spawn_deck(token, gain, params, move |cancel| {
            open_track(&downloads, &primary, fallback.as_ref(), &cancel, |dl| *slot.lock() = dl)
        });
        // Posição provisória até a produtora fazer o seek exato (a UI e o
        // planejador do AutoMix já veem a posição certa logo após um seek).
        src.shared.start_frame.store(start_ms * rate as u64 / 1000, std::sync::atomic::Ordering::Relaxed);
        self.tracks.lock().insert(token, Track { req, deck: src.shared.clone(), download: dl_slot });
        Box::new(src)
    }

    fn set_next(self: &Arc<Self>, req: Option<TrackRequest>, transition: TransitionRequest) {
        let rate = self.ctl.lock().rate;
        *self.planned.lock() = None;
        let kind = match transition {
            TransitionRequest::Gapless => Transition::Gapless,
            TransitionRequest::Cut => Transition::Cut,
            TransitionRequest::Crossfade { ms } => Transition::Crossfade { frames: ms as u64 * rate as u64 / 1000 },
            // Reserva enquanto a análise não fica pronta: crossfade da duração "sem estrutura".
            TransitionRequest::Automix => {
                let secs = self.automix.lock().unclear_seconds;
                Transition::Crossfade { frames: (secs * rate as f64) as u64 }
            }
            // Álbum: na dúvida, sem pausa (o que o álbum pede se for contínuo).
            TransitionRequest::AutomixAlbum => Transition::Gapless,
        };
        self.ctl.lock().next = req.clone().map(|r| (r, transition));
        // Gapless: a atual entrega o conversor de taxa para a próxima no fim do arquivo.
        let handoff = (req.is_some() && matches!(kind, Transition::Gapless)).then(Handoff::new);
        match self.current_deck() {
            Some(cur) => cur.set_successor(handoff.clone()),
            None => {
                if let Some(h) = &handoff {
                    h.decline();
                }
            }
        }
        let src = req.clone().map(|r| self.make_deck(r, 0, handoff));
        self.send(MixerCmd::SetNext(src, kind));
        if let (Some(next), true) = (req, transition.is_automix()) {
            let pair: Vec<TrackRequest> = self.current_request().into_iter().chain([next]).collect();
            self.request_urgent(&pair);
            self.try_plan();
        }
    }

    fn current_request(&self) -> Option<TrackRequest> {
        let cur = (*self.current.lock())?;
        self.tracks.lock().get(&cur).map(|t| t.req.clone())
    }

    fn request_analysis(&self, req: &TrackRequest, priority: u8) {
        let Some(worker) = self.analysis.lock().clone() else { return };
        if let Some(job) = analysis_job(req, priority) {
            worker.request(job);
        }
    }

    /// A que toca (e a próxima) na frente da fila de análise.
    fn request_urgent(&self, reqs: &[TrackRequest]) {
        let Some(worker) = self.analysis.lock().clone() else { return };
        worker.request_urgent(reqs.iter().filter_map(|r| analysis_job(r, 0)).collect());
    }

    fn analysis_of(&self, req: &TrackRequest) -> Option<Arc<TrackAnalysis>> {
        let worker = self.analysis.lock().clone()?;
        worker.get(req.analysis_key.as_deref()?)
    }

    /// Com as duas análises prontas, planeja e troca a reserva pela transição DJ.
    fn try_plan(self: &Arc<Self>) {
        let next = self.ctl.lock().next.clone();
        let Some((b_req, mode)) = next else { return };
        if !mode.is_automix() {
            return;
        }
        let Some(cur_token) = *self.current.lock() else { return };
        let (a_req, a_deck) = match self.tracks.lock().get(&cur_token) {
            Some(t) => (t.req.clone(), t.deck.clone()),
            None => return,
        };
        if self.planned.lock().as_ref().is_some_and(|(f, t, _)| *f == a_req.id && *t == b_req.id) {
            return;
        }
        let (Some(aa), Some(ab)) = (self.analysis_of(&a_req), self.analysis_of(&b_req)) else { return };
        let rate = self.ctl.lock().rate;
        let a_now = a_deck.native_position() as f64 / rate as f64;
        let settings = self.automix.lock().clone();
        if matches!(mode, TransitionRequest::AutomixAlbum) && automix::seamless(&aa, &ab) {
            // Álbum contínuo: fica a reserva sem pausa (já está no mixer).
            let left = (aa.duration - a_now).max(0.0);
            self.emit(EngineEvent::MixPlanned {
                from_id: a_req.id.clone(),
                to_id: b_req.id.clone(),
                summary: "álbum contínuo: emenda sem pausa, sem mixar".into(),
                beatmatched: false,
                starts_in_ms: (left * 1000.0) as u64,
            });
            *self.planned.lock() = Some((a_req.id, b_req.id, automix::gapless_plan(&aa)));
            return;
        }
        // Pânico no planejador (caso não previsto) fica só sem AutoMix nessa
        // troca: a música segue com a transição normal.
        let Ok(plan) = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| automix::plan(&aa, &ab, &settings, a_now))) else {
            log::error!("planejador do AutoMix entrou em pânico ({} → {})", a_req.id, b_req.id);
            return;
        };

        let start_native = (plan.from_start * rate as f64).round() as u64;
        // Folga para B ser preparada: baixar o trecho, buscar o ponto de
        // entrada e decodificar. Com pouco tempo, fica a transição de reserva
        // (a reserva já vem baixando desde o começo da faixa).
        if start_native <= a_deck.native_position() + rate as u64 * MIX_LEAD_SECS {
            return;
        }
        let len = ((plan.duration * rate as f64).round() as u64).max(rate as u64 / 100);
        let tempo = ((plan.speed - 1.0).abs() > 1e-4).then_some(TempoMap {
            speed: plan.speed,
            hold: len as f64,
            ramp: plan.ramp * rate as f64,
        });
        let deck_b = self.make_deck_tempo(b_req.clone(), (plan.to_start * 1000.0).round() as u64, None, tempo);
        let exec = AutomixExec {
            style: plan.style,
            start_native,
            len,
            swap_at: (plan.swap_at * len as f64) as u64,
            beat: (plan.beat * rate as f64) as u64,
            echo_buf: vec![0.0; rate as usize * 2 * 2],
            echo_pos: 0,
            mute_from: false,
        };
        if let Some(cur) = self.current_deck() {
            cur.set_successor(None);
        }
        self.send(MixerCmd::SetNext(Some(deck_b), Transition::Automix(Box::new(exec))));
        let starts_in_ms = (start_native - a_deck.native_position()) * 1000 / rate as u64;
        self.emit(EngineEvent::MixPlanned {
            from_id: a_req.id.clone(),
            to_id: b_req.id.clone(),
            summary: plan.summary.clone(),
            beatmatched: plan.beatmatched,
            starts_in_ms,
        });
        *self.planned.lock() = Some((a_req.id, b_req.id, plan));
    }

    /// Chamado pela fila de análise quando um resultado fica pronto.
    fn on_analysis(self: &Arc<Self>, key: &str, result: Option<&Arc<TrackAnalysis>>) {
        let asked = self.watchers.lock().remove(key).unwrap_or_default();
        // Informa a UI (BPM/tom) para as entradas da fila com essa música.
        if let Some(a) = result {
            let ids: Vec<String> = self
                .tracks
                .lock()
                .values()
                .filter(|t| t.req.analysis_key.as_deref() == Some(key))
                .map(|t| t.req.id.clone())
                .collect();
            let next_id = self.ctl.lock().next.as_ref().and_then(|(r, _)| (r.analysis_key.as_deref() == Some(key)).then(|| r.id.clone()));
            let mut seen = std::collections::HashSet::new();
            let server = self.analysis_from_server(key);
            for id in ids.into_iter().chain(next_id).chain(asked).filter(|id| seen.insert(id.clone())) {
                self.emit(analysis_event(id, a, server));
            }
            if server {
                self.replan_if_upgraded(key);
            }
        } else {
            // Falhou: quem pediu avulso não fica esperando à toa.
            for id in asked {
                self.emit(EngineEvent::Analysis { id, bpm: None, key: None, camelot: None, reliable: false, detail: "a análise falhou (formato ou download)".into() });
            }
        }
        self.try_plan();
    }

    fn analysis_from_server(&self, key: &str) -> bool {
        self.analysis.lock().as_ref().is_some_and(|w| w.is_from_server(key))
    }

    /// Chegou a análise do servidor de A ou de B com a transição já planejada
    /// (com a análise local de antes): planeja de novo se ainda dá tempo.
    fn replan_if_upgraded(self: &Arc<Self>, key: &str) {
        let Some((from_id, to_id, from_start)) = self.planned.lock().as_ref().map(|(f, t, p)| (f.clone(), t.clone(), p.from_start)) else {
            return;
        };
        let Some(cur_token) = *self.current.lock() else { return };
        let (a_key, a_deck) = match self.tracks.lock().get(&cur_token) {
            Some(t) if t.req.id == from_id => (t.req.analysis_key.clone(), t.deck.clone()),
            _ => return,
        };
        let b_key = self.ctl.lock().next.as_ref().filter(|(r, _)| r.id == to_id).and_then(|(r, _)| r.analysis_key.clone());
        if a_key.as_deref() != Some(key) && b_key.as_deref() != Some(key) {
            return;
        }
        let rate = self.ctl.lock().rate as f64;
        if from_start - a_deck.native_position() as f64 / rate > 8.0 {
            self.replan_after_seek();
        }
    }

    fn emit(&self, ev: EngineEvent) {
        let cb = self.callback.lock().clone();
        if let Some(cb) = cb {
            cb(ev);
        }
    }
}

fn analysis_event(id: String, a: &TrackAnalysis, server: bool) -> EngineEvent {
    let grids = a.grid_summary();
    let detail = if server { format!("análise do servidor (BK Analyzer)\n{grids}") } else { grids };
    EngineEvent::Analysis { id, bpm: a.bpm, key: a.key.clone(), camelot: a.camelot.clone(), reliable: a.has_beat(), detail }
}

fn replay_gain(gain_db: f32, peak: Option<f32>) -> f32 {
    let mut g = 10f32.powf(gain_db / 20.0);
    if let Some(p) = peak.filter(|p| *p > 0.0) {
        g = g.min(1.0 / p);
    }
    g.clamp(0.0, 4.0)
}

impl Engine {
    pub fn new(config: EngineConfig, callback: Option<EventCallback>) -> Result<Self> {
        let downloads = Arc::new(DownloadManager::new(config.cache_dir.join("audio"), config.cache_limit_bytes)?);
        downloads.start_offline_worker();
        let covers_dir = config.cache_dir.join("covers");
        std::fs::create_dir_all(&covers_dir)?;

        let (cmd_tx, cmd_rx) = rtrb::RingBuffer::<MixerCmd>::new(256);
        let (ev_tx, ev_rx) = rtrb::RingBuffer::<MixerEvent>::new(1024);
        let rate = output::device_rate(config.device_id.as_deref()).unwrap_or(48_000);
        let mixer = Mixer::new(rate, cmd_rx, ev_tx);
        let mixer_shared = mixer.shared.clone();
        let mixer = Arc::new(Mutex::new(mixer));
        let stream_failed = Arc::new(AtomicBool::new(false));

        let inner = Arc::new(Inner {
            ctl: Mutex::new(Control {
                cmd: cmd_tx,
                output: None,
                idle_closed: false,
                opened_at: Instant::now(),
                device_id: config.device_id.clone(),
                rate,
                next_token: 1,
                next: None,
                volume: 1.0,
            }),
            mixer,
            mixer_shared,
            vinyl_frames: Mutex::new(0),
            vinyl_secs: Mutex::new(0.0),
            downloads,
            tracks: Mutex::new(HashMap::new()),
            callback: Mutex::new(callback),
            stream_failed,
            wake_output: AtomicBool::new(false),
            running: AtomicBool::new(true),
            covers_dir,
            notifications: AtomicBool::new(false),
            #[cfg(any(target_os = "linux", target_os = "windows", target_os = "macos"))]
            desktop: Mutex::new(None),
            current: Mutex::new(None),
            analysis: Mutex::new(None),
            automix: Mutex::new(AutomixSettings::default()),
            planned: Mutex::new(None),
            watchers: Mutex::new(HashMap::new()),
            events_thread: OnceLock::new(),
            last_cmd_ms: AtomicU64::new(0),
            born: Instant::now(),
            last_position: Mutex::new(None),
        });

        if let Some(model_dir) = config.model_dir.clone() {
            let analyzer = Analyzer::new(model_dir, config.cache_dir.join("analysis"));
            let weak = Arc::downgrade(&inner);
            let worker = AnalysisWorker::start(
                analyzer,
                inner.downloads.clone(),
                Arc::new(move |key, result| {
                    if let Some(i) = weak.upgrade() {
                        i.on_analysis(key, result);
                    }
                }),
            );
            *inner.analysis.lock() = Some(worker);
        }

        if let Err(e) = inner.open_output() {
            if inner.ctl.lock().device_id.take().is_some() {
                // O dispositivo salvo sumiu (ex.: fone desconectado): usa o padrão.
                log::warn!("dispositivo salvo indisponível ({e:#}), usando o padrão");
                if let Err(e2) = inner.open_output() {
                    inner.emit(EngineEvent::Error { message: format!("Sem saída de áudio: {e2:#}") });
                }
            } else {
                log::warn!("sem saída de áudio: {e:#}");
                inner.emit(EngineEvent::Error { message: format!("Sem saída de áudio: {e:#}") });
            }
        }

        #[cfg(any(target_os = "linux", target_os = "windows", target_os = "macos"))]
        if config.media_controls {
            let weak = Arc::downgrade(&inner);
            let cb: EventCallback = Arc::new(move |ev| {
                if let Some(i) = weak.upgrade() {
                    i.emit(ev);
                }
            });
            *inner.desktop.lock() = Some(desktop::Desktop::new(&config.app_id, &config.app_name, cb));
        }

        let loop_inner = inner.clone();
        let handle = std::thread::Builder::new()
            .name("engine-events".into())
            .spawn(move || event_loop(loop_inner, ev_rx))?;
        let _ = inner.events_thread.set(handle.thread().clone());
        Ok(Engine { inner })
    }

    pub fn set_callback(&self, callback: Option<EventCallback>) {
        *self.inner.callback.lock() = callback;
    }

    // ---- Comandos ----

    pub fn play(&self, req: TrackRequest, start_ms: u64) {
        self.inner.ctl.lock().next = None;
        let src = self.inner.make_deck(req, start_ms, None);
        *self.inner.current.lock() = Some(src.shared.token);
        self.inner.send(MixerCmd::Play(src));
    }

    pub fn set_next(&self, req: Option<TrackRequest>, transition: TransitionRequest) -> Result<()> {
        self.inner.set_next(req, transition);
        Ok(())
    }

    pub fn seek(&self, position_ms: u64) {
        let cur = *self.inner.current.lock();
        let Some(token) = cur else { return };
        let req = match self.inner.tracks.lock().get(&token) {
            Some(t) => t.req.clone(),
            None => return,
        };
        self.inner.replace_current(req, position_ms);
        self.inner.replan_after_seek();
    }

    pub fn set_eq(&self, eq: mixer::EqSettings) {
        self.inner.send(MixerCmd::SetEq(eq));
    }

    pub fn set_automix(&self, settings: AutomixSettings) {
        *self.inner.automix.lock() = settings;
        // Replaneja a transição pendente com as regras novas.
        self.inner.replan_after_seek();
    }

    /// Pré-análise (prioridade baixa) de faixas que vêm depois na fila.
    /// Analisa avulso e responde com `EngineEvent::Analysis` para `req.id`
    /// (na hora, se já estiver pronta; sem BPM, se falhar).
    pub fn analyze(&self, req: &TrackRequest) {
        let Some(worker) = self.inner.analysis.lock().clone() else {
            self.inner.emit(EngineEvent::Analysis { id: req.id.clone(), bpm: None, key: None, camelot: None, reliable: false, detail: "análise indisponível".into() });
            return;
        };
        let Some(key) = req.analysis_key.clone() else { return };
        if let Some(a) = worker.get(&key) {
            self.inner.emit(analysis_event(req.id.clone(), &a, worker.is_from_server(&key)));
            // Local pronta, mas o servidor pode ter a dele: pergunta também.
            self.inner.request_analysis(req, 5);
            return;
        }
        if worker.has_failed(&key) {
            self.inner.emit(EngineEvent::Analysis { id: req.id.clone(), bpm: None, key: None, camelot: None, reliable: false, detail: "a análise falhou (formato ou download)".into() });
            return;
        }
        self.inner.watchers.lock().entry(key).or_default().push(req.id.clone());
        self.inner.request_analysis(req, 5);
    }

    pub fn set_analysis_model(&self, model: BeatModel) -> BeatModel {
        let Some(worker) = self.inner.analysis.lock().clone() else { return BeatModel::Small };
        let chosen = worker.analyzer().set_model(model);
        worker.clear_memory();
        chosen
    }

    /// Modelo em uso (sem trocar).
    pub fn set_analysis_model_query(&self) -> BeatModel {
        self.inner.analysis.lock().as_ref().map(|w| w.analyzer().model()).unwrap_or(BeatModel::Small)
    }

    pub fn analysis_model_dir(&self) -> Option<PathBuf> {
        self.inner.analysis.lock().as_ref().map(|w| w.analyzer().model_dir().to_path_buf())
    }

    pub fn seek_by(&self, delta_ms: i64) {
        let pos = self.position_ms().unwrap_or(0) as i64;
        self.seek((pos + delta_ms).max(0) as u64);
    }

    pub fn position_ms(&self) -> Option<u64> {
        let cur = (*self.inner.current.lock())?;
        self.inner.tracks.lock().get(&cur).map(|t| t.deck.position_ms())
    }

    pub fn pause(&self) {
        self.inner.send(MixerCmd::Pause);
    }

    pub fn resume(&self) {
        self.inner.send(MixerCmd::Resume);
    }

    pub fn toggle(&self) {
        if self.inner.mixer_shared.playing.load(Ordering::Relaxed) {
            self.pause();
        } else {
            self.resume();
        }
    }

    pub fn stop(&self) {
        self.inner.ctl.lock().next = None;
        self.inner.send(MixerCmd::Stop);
    }

    pub fn set_volume(&self, volume: f32) {
        self.inner.ctl.lock().volume = volume;
        self.inner.send(MixerCmd::SetVolume(volume));
        #[cfg(any(target_os = "linux", target_os = "windows", target_os = "macos"))]
        if let Some(d) = self.inner.desktop.lock().as_mut() {
            d.set_volume(volume as f64);
        }
    }

    /// Prepara a memória do disco de vinil para `secs` segundos de música.
    ///
    /// Tem que ser chamado **antes** do gesto — ao abrir a tela do vinil, por
    /// exemplo. O mixer só guarda o que toca depois de ter a memória, e
    /// memória que chega junto com a mão nasce vazia: aí voltar o disco não
    /// toca nada, que foi exatamente o defeito.
    pub fn prepare_vinyl(&self, secs: f32) {
        {
            let mut quer = self.inner.vinyl_secs.lock();
            // Só cresce: encolher a cada faixa curta seria alocar à toa (e
            // jogar fora o passado guardado).
            if secs > *quer {
                *quer = secs;
            }
        }
        self.inner.fit_vinyl();
    }

    /// Gira o disco de vinil. `None` solta o disco.
    pub fn set_vinyl(&self, spin: Option<(f32, f32)>) {
        self.inner
            .send(MixerCmd::Vinyl(spin.map(|(speed, max)| VinylSpin { speed, max })));
    }

    pub fn set_notifications(&self, enabled: bool) {
        self.inner.notifications.store(enabled, Ordering::Relaxed);
    }

    pub fn devices(&self) -> Result<Vec<DeviceInfo>> {
        output::list_devices()
    }

    pub fn set_device(&self, device_id: Option<String>) -> Result<()> {
        let previous = std::mem::replace(&mut self.inner.ctl.lock().device_id, device_id);
        if let Err(e) = self.inner.open_output() {
            // Não fica mudo: volta para o que estava funcionando.
            self.inner.ctl.lock().device_id = previous;
            let _ = self.inner.open_output();
            return Err(e);
        }
        Ok(())
    }

    pub fn prefetch(&self, req: &TrackRequest) {
        // Original que já se sabe que não abre: adianta a conversão.
        let src = match &req.fallback {
            Some(fb) if undecodable().lock().contains(&cache_key_of(&req.source())) => fb.clone(),
            _ => req.source(),
        };
        if let Some(key) = &src.cache_key {
            self.inner.downloads.prefetch(key, &src.url);
        }
    }

    /// Baixa para ouvir offline (fica fora da limpeza do cache).
    pub fn download_offline(&self, tracks: Vec<crate::stream::OfflineTrack>) {
        self.inner.downloads.pin(tracks);
    }

    pub fn offline_status(&self) -> crate::stream::OfflineStatus {
        self.inner.downloads.offline_status()
    }

    pub fn set_offline_parallel(&self, n: usize) {
        self.inner.downloads.set_offline_parallel(n);
    }

    pub fn set_offline_paused(&self, paused: bool) {
        self.inner.downloads.set_offline_paused(paused);
    }

    pub fn retry_offline_failed(&self) {
        self.inner.downloads.retry_offline_failed();
    }

    pub fn clear_offline_finished(&self) {
        self.inner.downloads.clear_offline_finished();
    }

    pub fn remove_offline(&self, keys: &[String]) {
        self.inner.downloads.unpin(keys);
    }

    pub fn is_cached(&self, key: &str) -> bool {
        self.inner.downloads.is_cached(key)
    }

    pub fn cache_size(&self) -> u64 {
        self.inner.downloads.cache_size()
    }

    pub fn clear_cache(&self) {
        self.inner.downloads.clear();
    }

    pub fn set_cache_limit(&self, bytes: u64) {
        self.inner.downloads.set_limit(bytes);
        self.inner.downloads.evict(&[]);
    }

    pub fn shutdown(&self) {
        if let Some(w) = self.inner.analysis.lock().as_ref() {
            w.stop();
        }
        self.stop();
        self.inner.running.store(false, Ordering::Relaxed);
        self.inner.ctl.lock().output = None;
    }
}

impl Drop for Engine {
    fn drop(&mut self) {
        self.inner.running.store(false, Ordering::Relaxed);
    }
}

// ---- Thread de eventos ----

/// Antecedência mínima para preparar a próxima faixa de uma transição do DJ.
const MIX_LEAD_SECS: u64 = 5;

/// Passo da thread de eventos tocando (ou logo depois de um comando).
const TICK_BUSY: Duration = Duration::from_millis(20);
/// Passo com a música parada: nada muda sozinho, e um comando novo acorda a
/// thread na hora. Antes era o mesmo passo curto, 66 vezes por segundo, horas
/// a fio com o app pausado.
const TICK_IDLE: Duration = Duration::from_millis(250);

/// Parado por esse tempo, a saída fecha. No celular é menor (bateria).
#[cfg(any(target_os = "android", target_os = "ios"))]
const IDLE_CLOSE: Duration = Duration::from_secs(30);
#[cfg(not(any(target_os = "android", target_os = "ios")))]
const IDLE_CLOSE: Duration = Duration::from_secs(120);

fn event_loop(inner: Arc<Inner>, mut ev_rx: rtrb::Consumer<MixerEvent>) {
    let mut last_pos = Instant::now();
    let mut last_gc = Instant::now();
    // checked_sub: logo depois de ligar o aparelho, o relógio monotônico pode
    // estar abaixo disso (no Windows, subtrair entraria em pânico).
    let long_ago = |s: u64| Instant::now().checked_sub(Duration::from_secs(s)).unwrap_or_else(Instant::now);
    let mut last_reopen = long_ago(10);
    let mut last_state = (false, false, false);
    let mut last_mpris_pos = Instant::now();
    let mut last_default_check = Instant::now();
    let mut idle_since: Option<Instant> = None;
    // Vigia da saída: último valor do contador de pedidos de som e quando mudou.
    let (mut last_hb, mut last_hb_at, mut last_watchdog) = (u64::MAX, Instant::now(), long_ago(60));
    // BK_IDLE_CLOSE_SECS: só para teste (fechar logo depois de pausar).
    let idle_close = std::env::var("BK_IDLE_CLOSE_SECS").ok().and_then(|s| s.parse().ok()).map(Duration::from_secs).unwrap_or(IDLE_CLOSE);

    while inner.running.load(Ordering::Relaxed) {
        while let Ok(ev) = ev_rx.pop() {
            handle_mixer_event(&inner, ev);
        }

        let has_track = inner.current.lock().is_some();
        let state = (
            inner.mixer_shared.playing.load(Ordering::Relaxed) && has_track,
            inner.mixer_shared.buffering.load(Ordering::Relaxed),
            has_track,
        );
        if state != last_state {
            last_state = state;
            inner.emit(EngineEvent::State { playing: state.0, buffering: state.1, has_track: state.2 });
            update_desktop_playback(&inner);
        }

        if last_pos.elapsed() >= Duration::from_millis(250) {
            last_pos = Instant::now();
            emit_position(&inner);
        }
        // MPRIS: reenvia a posição de vez em quando para relógio/celular não desalinharem.
        if state.0 && last_mpris_pos.elapsed() >= Duration::from_secs(5) {
            last_mpris_pos = Instant::now();
            update_desktop_playback(&inner);
        }

        // Parado por um tempo: fecha a saída, para o sistema não manter o áudio
        // (e a CPU, no celular) acordado tocando silêncio. Uma pausa curta não
        // fecha nada: despausar é na hora, sem esperar a caixa Bluetooth acordar.
        // Qualquer comando novo reabre (ver `send`), numa saída nova: retomar a
        // antiga às vezes não voltava a pedir som e o play não saía.
        if state.0 || state.1 {
            idle_since = None;
        } else if idle_since.get_or_insert_with(Instant::now).elapsed() >= idle_close {
            let mut ctl = inner.ctl.lock();
            if ctl.output.is_some() && !ctl.idle_closed {
                ctl.output = None;
                ctl.idle_closed = true;
            }
        }
        if inner.wake_output.swap(false, Ordering::Relaxed) && inner.ctl.lock().idle_closed {
            idle_since = None;
            if let Err(e) = inner.open_output() {
                log::warn!("reabrindo saída de áudio: {e:#}");
                inner.stream_failed.store(true, Ordering::Relaxed);
            }
        }

        // Saída aberta que parou de pedir som (3 s, fora a abertura): reabre.
        let beat = {
            let ctl = inner.ctl.lock();
            ctl.output.as_ref().map(|o| (o.heartbeat.load(Ordering::Relaxed), ctl.opened_at))
        };
        if let Some((hb, opened_at)) = beat {
            if hb != last_hb {
                (last_hb, last_hb_at) = (hb, Instant::now());
            }
            let quiet = last_hb_at.max(opened_at).elapsed();
            if quiet >= Duration::from_secs(3) && last_watchdog.elapsed() >= Duration::from_secs(5) {
                last_watchdog = Instant::now();
                eprintln!("[áudio] a saída parou de pedir som há {:.1} s; reabrindo", quiet.as_secs_f64());
                if let Err(e) = inner.open_output() {
                    log::warn!("reabrindo saída de áudio: {e:#}");
                    inner.stream_failed.store(true, Ordering::Relaxed);
                }
            }
        }

        if inner.stream_failed.load(Ordering::Relaxed) && last_reopen.elapsed() >= Duration::from_secs(2) {
            last_reopen = Instant::now();
            if let Err(e) = inner.open_output() {
                log::warn!("reabrindo saída de áudio: {e:#}");
            }
        }

        if last_default_check.elapsed() >= Duration::from_secs(2) {
            last_default_check = Instant::now();
            inner.follow_default_output();
        }

        if last_gc.elapsed() >= Duration::from_secs(5) {
            last_gc = Instant::now();
            let keep: Vec<String> = {
                let tracks = inner.tracks.lock();
                tracks.values().filter_map(|t| t.req.cache_key.clone()).collect()
            };
            inner.downloads.gc(&keep);
        }

        let busy = state.0 || state.1 || inner.mixer_shared.transitioning.load(Ordering::Relaxed) || inner.recently_commanded();
        std::thread::park_timeout(if busy { TICK_BUSY } else { TICK_IDLE });
    }
}

fn emit_position(inner: &Inner) {
    let cur = *inner.current.lock();
    let Some(token) = cur else { return };
    let info = {
        let tracks = inner.tracks.lock();
        tracks.get(&token).map(|t| {
            let buffered = t.download.lock().as_ref().and_then(|d| d.progress()).or(Some(1.0));
            (
                t.req.id.clone(),
                t.deck.position_ms(),
                t.deck.duration_ms().or(t.req.duration_ms),
                buffered,
            )
        })
    };
    if let Some(pos) = info {
        {
            let mut last = inner.last_position.lock();
            if last.as_ref() == Some(&pos) {
                return;
            }
            *last = Some(pos.clone());
        }
        let (id, position_ms, duration_ms, buffered) = pos;
        inner.emit(EngineEvent::Position { id, position_ms, duration_ms, buffered });
    }
}

fn handle_mixer_event(inner: &Arc<Inner>, ev: MixerEvent) {
    match ev {
        MixerEvent::Started(token) => {
            *inner.current.lock() = Some(token);
            // Faixa (re)começou: a posição vai para o app mesmo igual à última.
            *inner.last_position.lock() = None;
            let req = inner.tracks.lock().get(&token).map(|t| t.req.clone());
            if let Some(req) = req {
                // A "próxima" virou atual: esquece o pedido de próxima.
                {
                    let mut ctl = inner.ctl.lock();
                    if ctl.next.as_ref().is_some_and(|(n, _)| n.id == req.id) {
                        ctl.next = None;
                    }
                }
                inner.emit(EngineEvent::TrackStarted { id: req.id.clone() });
                let planned = inner.planned.lock().take();
                if let Some((from_id, to_id, plan)) = planned {
                    if to_id == req.id && plan.duration > 0.0 {
                        inner.emit(EngineEvent::MixStarted {
                            from_id,
                            to_id,
                            summary: plan.summary.clone(),
                            style: format!("{:?}", plan.style),
                            duration_ms: (plan.duration * 1000.0) as u64,
                        });
                    }
                }
                on_track_started(inner, token, &req);
                // Análise da nova atual (se ainda não tem) já na frente da fila.
                inner.request_urgent(std::slice::from_ref(&req));
            }
            emit_position(inner);
        }
        MixerEvent::Replaced(token) => {
            *inner.current.lock() = Some(token);
            *inner.last_position.lock() = None;
            emit_position(inner);
            update_desktop_playback(inner);
        }
        MixerEvent::Finished(token) => {
            let info = inner.tracks.lock().get(&token).map(|t| (t.req.id.clone(), t.deck.error.lock().clone()));
            if let Some((id, error)) = info {
                inner.emit(EngineEvent::TrackEnded { id, error });
            }
            let mut cur = inner.current.lock();
            if *cur == Some(token) {
                *cur = None;
            }
        }
        MixerEvent::Stopped => {
            *inner.current.lock() = None;
        }
        MixerEvent::Buffering(_) => {}
        MixerEvent::Garbage(src) => {
            let token = src.shared.token;
            drop(src);
            inner.tracks.lock().remove(&token);
        }
        // Memória velha do disco: liberar aqui, e não no callback de áudio.
        MixerEvent::VinylTrash(velha) => drop(velha),
    }
}

fn cover_path(inner: &Inner, req: &TrackRequest) -> Option<PathBuf> {
    let url = req.cover_url.as_ref()?;
    if !url.contains("://") || url.starts_with("file://") {
        return Some(PathBuf::from(url.trim_start_matches("file://")));
    }
    let key = req.cover_key.clone().unwrap_or_else(|| url.clone());
    Some(inner.covers_dir.join(format!("{:016x}.jpg", fnv1a64(&key))))
}

fn on_track_started(inner: &Arc<Inner>, token: u64, req: &TrackRequest) {
    let path = cover_path(inner, req);
    let have_cover = path.as_ref().is_some_and(|p| p.exists());
    let will_fetch = !have_cover && path.is_some();
    // Se a capa ainda vai ser baixada, a notificação espera por ela (evita mostrar sem imagem).
    publish_track(inner, req, if have_cover { path.clone() } else { None }, !will_fetch);

    // Baixa a capa em segundo plano e atualiza MPRIS/notificação quando chegar.
    if let (false, Some(path), Some(url)) = (have_cover, path, req.cover_url.clone()) {
        let weak = Arc::downgrade(inner);
        let req = req.clone();
        let _ = std::thread::Builder::new().name("cover".into()).spawn(move || {
            let ok = download_cover(&url, &path).is_ok();
            if let Some(inner) = weak.upgrade() {
                if *inner.current.lock() == Some(token) {
                    publish_track(&inner, &req, ok.then_some(path), true);
                }
            }
        });
    }
}

fn analysis_job(req: &TrackRequest, priority: u8) -> Option<AnalysisJob> {
    Some(AnalysisJob {
        key: req.analysis_key.clone()?,
        source: req.source(),
        fallback: req.fallback.clone(),
        remote: req.analysis_url.clone(),
        priority,
    })
}

fn download_cover(url: &str, path: &std::path::Path) -> Result<()> {
    let mut resp = ureq::get(url).call()?;
    let bytes = resp.body_mut().with_config().limit(20 * 1024 * 1024).read_to_vec()?;
    if bytes.is_empty() {
        return Err(anyhow!("capa vazia"));
    }
    let tmp = path.with_extension("tmp");
    std::fs::write(&tmp, &bytes)?;
    std::fs::rename(&tmp, path)?;
    Ok(())
}

#[allow(unused_variables)]
fn publish_track(inner: &Arc<Inner>, req: &TrackRequest, cover: Option<PathBuf>, notify: bool) {
    #[cfg(any(target_os = "linux", target_os = "windows", target_os = "macos"))]
    {
        let mut desktop = inner.desktop.lock();
        if let Some(d) = desktop.as_mut() {
            d.set_metadata(&req.title, &req.artist, &req.album, cover.as_deref(), req.duration_ms);
            if notify && inner.notifications.load(Ordering::Relaxed) {
                let body = match (req.artist.is_empty(), req.album.is_empty()) {
                    (false, false) => format!("{} — {}", req.artist, req.album),
                    (false, true) => req.artist.clone(),
                    _ => req.album.clone(),
                };
                d.notify(desktop::NotifyMsg { title: req.title.clone(), body, image: cover });
            }
        }
    }
}

fn update_desktop_playback(inner: &Arc<Inner>) {
    #[cfg(any(target_os = "linux", target_os = "windows", target_os = "macos"))]
    {
        let cur = *inner.current.lock();
        let pos = cur.and_then(|t| inner.tracks.lock().get(&t).map(|t| t.deck.position_ms()));
        let playing = inner.mixer_shared.playing.load(Ordering::Relaxed);
        if let Some(d) = inner.desktop.lock().as_mut() {
            d.set_playback(playing, cur.is_some(), pos);
        }
    }
    #[cfg(not(any(target_os = "linux", target_os = "windows", target_os = "macos")))]
    let _ = inner;
}

#[cfg(test)]
mod tests {
    use super::*;

    fn wav(path: &std::path::Path) {
        let spec = hound::WavSpec { channels: 1, sample_rate: 8000, bits_per_sample: 16, sample_format: hound::SampleFormat::Int };
        let mut w = hound::WavWriter::create(path, spec).unwrap();
        for i in 0..800 {
            w.write_sample(((i as f32 * 0.1).sin() * 9000.0) as i16).unwrap();
        }
        w.finalize().unwrap();
    }

    #[test]
    fn unreadable_original_plays_the_server_conversion() {
        let dir = std::env::temp_dir().join(format!("bk-open-track-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let downloads = DownloadManager::new(dir.join("cache"), u64::MAX).unwrap();
        // "Original" num formato que nenhum decodificador lê (nem o ffmpeg).
        let bad = dir.join("musica.xyz");
        std::fs::write(&bad, b"TTA1 isto nao e audio de verdade").unwrap();
        let good = dir.join("convertida.wav");
        wav(&good);
        let primary = AudioSource { url: bad.to_string_lossy().into(), cache_key: Some("conta:song:1".into()), format_hint: Some("xyz".into()) };
        let fallback = AudioSource { url: good.to_string_lossy().into(), cache_key: None, format_hint: Some("wav".into()) };
        let cancel = Arc::new(AtomicBool::new(false));

        // Sem conversão: o erro é de formato não suportado.
        let e = open_track(&downloads, &primary, None, &cancel, |_| {}).err().unwrap();
        assert!(decoder::is_unsupported(&e), "{e:#}");
        // Com conversão: toca ela, e lembra que o original não abre.
        let d = open_track(&downloads, &primary, Some(&fallback), &cancel, |_| {}).unwrap();
        assert_eq!((d.sample_rate, d.channels), (8000, 1));
        assert!(undecodable().lock().contains("conta:song:1"));
        // Da próxima vez nem abre o original (que agora nem existe mais).
        std::fs::remove_file(&bad).unwrap();
        assert!(open_track(&downloads, &primary, Some(&fallback), &cancel, |_| {}).is_ok());
        // Erro que não é de formato (arquivo sumiu) não cai na conversão.
        let gone = AudioSource { url: dir.join("nao-existe.flac").to_string_lossy().into(), ..Default::default() };
        assert!(open_track(&downloads, &gone, Some(&fallback), &cancel, |_| {}).is_err());
        let _ = std::fs::remove_dir_all(&dir);
    }

    /// Servidor que responde 200 com `body` a tudo, como o Navidrome faz com erro.
    fn serve_body(content_type: &'static str, body: &'static str) -> String {
        use std::io::{BufRead, BufReader, Write};
        let listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        let addr = listener.local_addr().unwrap();
        std::thread::spawn(move || {
            for stream in listener.incoming().flatten() {
                let mut reader = BufReader::new(stream.try_clone().unwrap());
                let mut line = String::new();
                while reader.read_line(&mut line).unwrap_or(0) > 0 && line != "\r\n" {
                    line.clear();
                }
                let mut s = stream;
                let head = format!(
                    "HTTP/1.1 200 OK\r\nContent-Type: {content_type}\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
                    body.len()
                );
                let _ = s.write_all(head.as_bytes());
                let _ = s.write_all(body.as_bytes());
            }
        });
        format!("http://{addr}/rest/stream")
    }

    /// Música trocada no servidor (o MP3 virou FLAC com outro id): o id velho
    /// responde 200 com o erro em JSON. Era guardado no cache como se fosse a
    /// música e virava "formato não reconhecido"; o app precisa do texto do
    /// servidor para procurar a versão nova.
    #[test]
    fn server_error_body_is_an_error_not_audio() {
        let dir = std::env::temp_dir().join(format!("bk-server-error-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        let downloads = DownloadManager::new(dir.join("cache"), u64::MAX).unwrap();
        let cancel = Arc::new(AtomicBool::new(false));
        let json = serve_body(
            "application/json",
            r#"{"subsonic-response":{"status":"failed","version":"1.16.1","error":{"code":0,"message":"Internal Server Error: open /music/a/01 - Big Mode.mp3: no such file or directory"}}}"#,
        );
        let src = AudioSource { url: json.clone(), cache_key: Some("conta:song:velho".into()), format_hint: Some("mp3".into()) };
        let conv = AudioSource { url: format!("{json}?format=mp3"), cache_key: Some("conta:song:velho:mp3".into()), format_hint: Some("mp3".into()) };
        let e = format!("{:#}", open_track(&downloads, &src, Some(&conv), &cancel, |_| {}).err().unwrap());
        assert!(e.contains("servidor: Internal Server Error: open /music/a/01 - Big Mode.mp3: no such file"), "{e}");
        assert!(!downloads.is_cached("conta:song:velho"), "o erro não pode virar música no cache");

        // O que o Navidrome 0.63 manda de verdade (o app não pede f=json no stream).
        let xml = serve_body(
            "application/xml",
            r#"<subsonic-response xmlns="http://subsonic.org/restapi" status="failed" version="1.16.1" type="navidrome" serverVersion="0.63.2 (be10f89c)" openSubsonic="true"><error code="0" message="Internal Server Error: open /music/Mandragora - BIG MODE/01 - Big Mode.mp3: no such file or directory"></error></subsonic-response>"#,
        );
        let src = AudioSource { url: xml.clone(), cache_key: Some("conta:song:xml".into()), format_hint: Some("mp3".into()) };
        let conv = AudioSource { url: format!("{xml}?format=mp3"), cache_key: Some("conta:song:xml:mp3".into()), format_hint: Some("mp3".into()) };
        let e = format!("{:#}", open_track(&downloads, &src, Some(&conv), &cancel, |_| {}).err().unwrap());
        assert!(e.contains("servidor: Internal Server Error: open /music/Mandragora - BIG MODE/01 - Big Mode.mp3"), "{e}");
        assert!(!downloads.is_cached("conta:song:xml") && !downloads.is_cached("conta:song:xml:mp3"));
        let _ = std::fs::remove_dir_all(&dir);
    }
}
