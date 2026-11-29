//! Mixer: roda dentro do callback de áudio (tempo real — sem alocação, sem trava).
//!
//! Mantém a faixa atual, a próxima (pré-carregada) e, durante uma transição, a
//! que está saindo. Transições:
//! - **Gapless:** sobrepõe a cauda do filtro de conversão da faixa que sai com o
//!   pré-eco da que entra, ambas em ganho 1 (overlap-add), de modo que a soma é
//!   o sinal contínuo original.
//! - **Crossfade:** curvas equal-power (cos/sen) pela duração pedida.
//! - **Corte:** troca seca quando a atual termina.

use std::f32::consts::FRAC_PI_2;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::Arc;

use super::automix::MixStyle;
use super::deck::DeckSource;

const BLOCK: usize = 512;

#[derive(Debug)]
pub enum Transition {
    Gapless,
    Crossfade { frames: u64 },
    Cut,
    /// Transição DJ planejada (AutoMix): começa num frame exato de A.
    Automix(Box<AutomixExec>),
}

impl Transition {
    fn is_gapless(&self) -> bool {
        matches!(self, Transition::Gapless)
    }
}

/// Parâmetros de execução de uma transição AutoMix (em frames do dispositivo).
#[derive(Debug)]
pub struct AutomixExec {
    pub style: MixStyle,
    /// Frame da linha do tempo ORIGINAL de A em que a transição começa.
    pub start_native: u64,
    pub len: u64,
    /// Deslocamento (frames) da troca de grave / corte do eco.
    pub swap_at: u64,
    /// Duração de uma batida (frames): rampa da troca de grave e tempo do eco.
    pub beat: u64,
    /// Linha de atraso pré-alocada para o eco (estéreo intercalado). O mixer
    /// já vai gravando a faixa atual nela antes da transição começar, para a
    /// primeira repetição sair no lugar da música, sem buraco.
    pub echo_buf: Vec<f32>,
    /// Posição de escrita na linha de atraso.
    #[doc(hidden)]
    pub echo_pos: usize,
    /// Só para testes: silencia A para medir o alinhamento de B.
    pub mute_from: bool,
}

/// Equalizador gráfico de 10 bandas (oitavas de 31 Hz a 16 kHz).
#[derive(Debug, Clone, Copy)]
pub struct EqSettings {
    pub enabled: bool,
    pub preamp_db: f32,
    pub gains_db: [f32; 10],
}

pub const EQ_FREQS: [f32; 10] = [31.25, 62.5, 125.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0, 8000.0, 16000.0];

/// Biquad peaking (RBJ), forma direta II transposta, estéreo.
#[derive(Clone, Copy, Default)]
struct PeakBand {
    b0: f32,
    b1: f32,
    b2: f32,
    a1: f32,
    a2: f32,
    z1: [f32; 2],
    z2: [f32; 2],
    active: bool,
}

impl PeakBand {
    fn set(&mut self, freq: f32, gain_db: f32, rate: u32) {
        self.active = gain_db.abs() > 0.05 && freq < rate as f32 * 0.45;
        if !self.active {
            return;
        }
        let a = 10f32.powf(gain_db / 40.0);
        let w0 = 2.0 * std::f32::consts::PI * freq / rate as f32;
        let (sn, cs) = w0.sin_cos();
        let alpha = sn / (2.0 * 1.41);
        let a0 = 1.0 + alpha / a;
        self.b0 = (1.0 + alpha * a) / a0;
        self.b1 = -2.0 * cs / a0;
        self.b2 = (1.0 - alpha * a) / a0;
        self.a1 = -2.0 * cs / a0;
        self.a2 = (1.0 - alpha / a) / a0;
    }

    #[inline]
    fn run(&mut self, x: f32, ch: usize) -> f32 {
        let y = self.b0 * x + self.z1[ch];
        self.z1[ch] = self.b1 * x - self.a1 * y + self.z2[ch];
        self.z2[ch] = self.b2 * x - self.a2 * y;
        y
    }
}

struct Equalizer {
    settings: EqSettings,
    bands: [PeakBand; 10],
    preamp: f32,
}

impl Equalizer {
    fn new() -> Self {
        Self {
            settings: EqSettings { enabled: false, preamp_db: 0.0, gains_db: [0.0; 10] },
            bands: [PeakBand::default(); 10],
            preamp: 1.0,
        }
    }

    fn configure(&mut self, s: EqSettings, rate: u32) {
        self.settings = s;
        self.preamp = 10f32.powf(s.preamp_db / 20.0);
        for (i, b) in self.bands.iter_mut().enumerate() {
            b.set(EQ_FREQS[i], s.gains_db[i], rate);
        }
    }

    #[inline]
    fn process(&mut self, block: &mut [f32]) {
        if !self.settings.enabled {
            return;
        }
        for f in block.chunks_exact_mut(2) {
            let (mut l, mut r) = (f[0] * self.preamp, f[1] * self.preamp);
            for b in self.bands.iter_mut().filter(|b| b.active) {
                l = b.run(l, 0);
                r = b.run(r, 1);
            }
            f[0] = l;
            f[1] = r;
        }
    }
}

pub enum MixerCmd {
    /// Toca agora (troca rápida com fade curto). Descarta a próxima.
    Play(Box<DeckSource>),
    /// Mesma faixa em outra posição (seek). Mantém a próxima.
    ReplaceCurrent(Box<DeckSource>),
    SetNext(Option<Box<DeckSource>>, Transition),
    Pause,
    Resume,
    Stop,
    SetVolume(f32),
    SetEq(EqSettings),
    /// Girar o disco de vinil (`None` = soltou o disco).
    Vinyl(Option<VinylSpin>),
    /// Memória do disco, do tamanho pedido. Vem pronta de fora (aqui dentro
    /// não se aloca) e tem que chegar **antes** do gesto: é a partir dela que
    /// o mixer guarda o que toca, e sem passado guardado não há como voltar.
    VinylMemory(Box<Vec<i16>>),
}

/// Como o disco está sendo girado agora.
#[derive(Clone, Copy, Debug)]
pub struct VinylSpin {
    /// Velocidade da agulha: 1 é o normal, 0 é o disco parado na mão e
    /// negativo toca de trás para frente.
    pub speed: f32,
    /// Acima disto a agulha levanta (vira chiado). Zero ou infinito = sem
    /// limite, escolha de quem quiser ouvir o giro inteiro.
    pub max: f32,
}

impl VinylSpin {
    /// Sem limite é guardado como infinito, que passa pelas contas sozinho.
    fn limit(&self) -> f32 {
        if self.max > 0.0 { self.max } else { f32::INFINITY }
    }
}

pub enum MixerEvent {
    Started(u64),
    Replaced(u64),
    Finished(u64),
    Stopped,
    Buffering(bool),
    Garbage(Box<DeckSource>),
    /// Memória do disco trocada de tamanho: some com a velha fora do callback.
    VinylTrash(Vec<i16>),
}

#[derive(Default)]
pub struct MixerShared {
    pub current: AtomicU64,
    pub playing: AtomicBool,
    pub buffering: AtomicBool,
    pub transitioning: AtomicBool,
}

#[derive(Clone, Copy, Debug)]
struct Ramp {
    v: f32,
    target: f32,
    step: f32,
}

impl Ramp {
    fn new(v: f32) -> Self {
        Self { v, target: v, step: 0.0 }
    }

    fn set(&mut self, target: f32, frames: u32) {
        self.target = target;
        if frames == 0 || (target - self.v).abs() < f32::EPSILON {
            self.v = target;
            self.step = 0.0;
        } else {
            self.step = (target - self.v) / frames as f32;
        }
    }

    #[inline]
    fn tick(&mut self) -> f32 {
        if self.step != 0.0 {
            self.v += self.step;
            if (self.step > 0.0 && self.v >= self.target) || (self.step < 0.0 && self.v <= self.target) {
                self.v = self.target;
                self.step = 0.0;
            }
        }
        self.v
    }

    fn settled_at(&self, value: f32) -> bool {
        self.step == 0.0 && (self.v - value).abs() < f32::EPSILON
    }
}

/// Filtro de estado variável (TPT, Andrew Simper): passa-baixas/altas estáveis
/// mesmo com a frequência de corte variando.
#[derive(Clone, Copy, Default)]
struct Svf {
    a1: f32,
    a2: f32,
    a3: f32,
    k: f32,
    ic1: [f32; 2],
    ic2: [f32; 2],
}

impl Svf {
    fn set(&mut self, cutoff: f32, rate: u32) {
        let fc = cutoff.clamp(10.0, rate as f32 * 0.45);
        let g = (std::f32::consts::PI * fc / rate as f32).tan();
        self.k = std::f32::consts::SQRT_2;
        self.a1 = 1.0 / (1.0 + g * (g + self.k));
        self.a2 = g * self.a1;
        self.a3 = g * self.a2;
    }

    /// Retorna (passa-baixas, passa-altas) para o canal `ch`.
    #[inline]
    fn run(&mut self, x: f32, ch: usize) -> (f32, f32) {
        let v3 = x - self.ic2[ch];
        let v1 = self.a1 * self.ic1[ch] + self.a2 * v3;
        let v2 = self.ic2[ch] + self.a2 * self.ic1[ch] + self.a3 * v3;
        self.ic1[ch] = 2.0 * v1 - self.ic1[ch];
        self.ic2[ch] = 2.0 * v2 - self.ic2[ch];
        (v2, x - self.k * v1 - v2)
    }
}

/// Efeitos de DJ de um deck durante a transição.
#[derive(Clone, Copy, Default)]
struct SlotFx {
    bass: Svf,
    bass_ready: bool,
    sweep: Svf,
}

struct Slot {
    src: Box<DeckSource>,
    skip_lead: bool,
    fade: Ramp,
    fx: SlotFx,
}

impl Slot {
    fn new(src: Box<DeckSource>, skip_lead: bool, fade_in: u32) -> Self {
        let mut fade = Ramp::new(if fade_in > 0 { 0.0 } else { 1.0 });
        fade.set(1.0, fade_in);
        Self { src, skip_lead, fade, fx: SlotFx::default() }
    }

    fn token(&self) -> u64 {
        self.src.shared.token
    }

    /// Lê até `n` frames no `buf` (zera o que faltar). Retorna frames lidos.
    fn pull(&mut self, buf: &mut [f32], n: usize) -> usize {
        let frames = self.pull_raw(buf, n);
        self.src.shared.consumed.fetch_add(frames as u64, Ordering::Relaxed);
        frames
    }

    /// Igual, sem mexer na posição tocada: com o disco na mão quem manda na
    /// posição é a agulha do [`Vinyl`], não o que saiu do anel.
    fn pull_raw(&mut self, buf: &mut [f32], n: usize) -> usize {
        let sh = &self.src.shared;
        if self.skip_lead {
            let lead = sh.lead_in.load(Ordering::Relaxed);
            let mut consumed = sh.consumed.load(Ordering::Relaxed);
            while consumed < lead {
                let want = (((lead - consumed) as usize) * 2).min(buf.len());
                let (got, _) = self.src.ring.pop_partial_slice(&mut buf[..want]);
                let frames = got.len() / 2;
                if frames == 0 {
                    break;
                }
                consumed += frames as u64;
            }
            sh.consumed.store(consumed, Ordering::Relaxed);
            if consumed >= lead {
                self.skip_lead = false;
            }
        }
        let want = n * 2;
        let (got, _) = self.src.ring.pop_partial_slice(&mut buf[..want]);
        let got = got.len();
        buf[got..want].fill(0.0);
        got / 2
    }
}

/// Teto de RAM da memória do disco. Quem escolhe o tamanho é o app (pela
/// duração da faixa), mas não passa daqui: a 48 kHz dá quase 6 minutos, que é
/// a música inteira na maioria dos casos.
pub const VINYL_MEMORY_MAX_BYTES: usize = 64 << 20;

/// A memória guarda em 16 bits, metade da RAM do f32 e sem diferença audível
/// para girar o disco. A escala deixa uma oitava de folga (até ±2,0), porque
/// amostra de arquivo com perda passa de 1,0 de vez em quando.
const VINYL_SCALE: f32 = 16384.0;

fn to_i16(x: f32) -> i16 {
    (x.clamp(-2.0, 2.0) * VINYL_SCALE) as i16
}

fn from_i16(x: i16) -> f32 {
    x as f32 / VINYL_SCALE
}

/// Acima do limite não é mais som de disco, é chiado: a agulha levanta. O
/// limite é escolhido nos ajustes; a agulha começa a sumir nesta fração dele.
const VINYL_FADE_AT: f32 = 0.75;

/// Abaixo disto o disco está parado na mão, e disco parado não faz som (a
/// interpolação seguraria uma amostra só, o que vira um estalo contínuo).
const VINYL_MIN_SPEED: f32 = 0.05;

/// A velocidade leva este tempo para chegar onde o dedo pediu (degrau estala).
const VINYL_RAMP_SECS: f32 = 0.015;

/// O ganho da agulha também sobe e desce em rampa: cortar o som de uma vez,
/// ao encostar na parede da memória ou ao passar do limite, é um clique.
const VINYL_GAIN_RAMP_SECS: f32 = 0.004;

/// Leitura do deck com velocidade variável, para girar a capa como um vinil.
///
/// A agulha anda num índice **fracionário** e o áudio sai por interpolação
/// entre dois frames: acelerar sobe o tom, desacelerar desce, e velocidade
/// negativa toca de trás para frente — o som de um disco de verdade. É por isso
/// que o time-stretch do AutoMix não serve aqui: ele **segura** o tom, que é
/// justamente o que tem que se mexer.
///
/// O que já saiu do anel do deck fica guardado num anel próprio
/// ([`VINYL_MEMORY_SECS`]); sem essa memória não haveria como voltar.
struct Vinyl {
    /// O que já foi lido do deck (estéreo intercalado, 16 bits), em anel.
    memory: Vec<i16>,
    /// Frames válidos na memória.
    filled: usize,
    /// Primeiro frame ainda não lido do deck (na contagem do deck).
    head: u64,
    /// Em que ponto da faixa está o próximo frame que o deck vai entregar.
    pull_at: u64,
    /// A agulha, fracionária: é dela que sai o tom.
    pos: f64,
    /// Velocidade que o dedo pediu e a que está valendo.
    target: f32,
    speed: f32,
    /// Passo da rampa de velocidade, por frame.
    step: f32,
    /// Acima disto a agulha levanta (infinito = sem limite).
    max: f32,
    /// Ganho da agulha agora, e o passo da rampa dele.
    gain: f32,
    gain_step: f32,
    /// Passagem do anel do deck para a memória.
    tmp: Vec<f32>,
    active: bool,
}

impl Vinyl {
    fn new(rate: u32) -> Self {
        Self {
            // Vazia: o app manda a memória do tamanho da faixa no primeiro
            // gesto, e aqui dentro não se aloca.
            memory: Vec::new(),
            filled: 0,
            head: 0,
            pull_at: 0,
            pos: 0.0,
            target: 1.0,
            speed: 1.0,
            step: 1.0 / (rate as f32 * VINYL_RAMP_SECS),
            max: f32::INFINITY,
            gain: 1.0,
            gain_step: 1.0 / (rate as f32 * VINYL_GAIN_RAMP_SECS),
            tmp: vec![0.0; BLOCK * 2],
            active: false,
        }
    }

    fn frames(&self) -> usize {
        self.memory.len() / 2
    }

    /// O mais antigo que a memória ainda guarda.
    fn oldest(&self) -> u64 {
        self.head.saturating_sub(self.filled as u64)
    }

    /// Outra música: o que está guardado não é passado dela.
    fn forget(&mut self) {
        self.active = false;
        self.filled = 0;
    }

    /// A saída reabriu noutra taxa. Os passos das rampas dependem dela, e o
    /// que estava guardado foi gravado na taxa velha — mas o **buffer fica**.
    ///
    /// Trocar o `Vinyl` inteiro aqui era um defeito: o buffer voltava vazio,
    /// `grab` desistia calado em `memory.is_empty()` e o disco girava sem som
    /// até a tela ser reaberta. E a saída reabre à beça num celular (fone,
    /// Bluetooth, volta da inatividade), então dava "de vez em quando não
    /// funciona".
    fn set_rate(&mut self, rate: u32) {
        self.step = 1.0 / (rate as f32 * VINYL_RAMP_SECS);
        self.gain_step = 1.0 / (rate as f32 * VINYL_GAIN_RAMP_SECS);
        self.forget();
    }

    /// Pega o disco no ponto em que a faixa está agora, aproveitando o que já
    /// estava guardado: é esse passado que dá para voltar girando.
    fn grab(&mut self, at: u64) {
        if self.memory.is_empty() {
            return;
        }
        self.active = true;
        // O deck vai entregar, a partir do próximo frame, o áudio deste ponto.
        self.pull_at = at;
        if at > self.head || at < self.oldest() {
            self.filled = 0;
            self.head = at;
        }
        self.pos = at as f64;
        self.speed = 1.0;
        self.target = 1.0;
        self.gain = 1.0;
    }

    /// Copia `buf` para a memória terminando no frame `at` da faixa.
    fn write(&mut self, at: u64, buf: &[f32]) {
        let frames = buf.len() / 2;
        let start = at.saturating_sub(frames as u64) as usize;
        let cap = self.frames();
        for i in 0..frames {
            let w = ((start + i) % cap) * 2;
            self.memory[w] = to_i16(buf[i * 2]);
            self.memory[w + 1] = to_i16(buf[i * 2 + 1]);
        }
        // Só conta como memória nova o que passou do que já havia.
        let grown = at.saturating_sub(self.head) as usize;
        self.head = self.head.max(at);
        self.filled = (self.filled + grown).min(cap);
    }

    /// Vai guardando o que a faixa toca normalmente, para o disco já ter
    /// passado quando a mão pegar nele. Sem isto a memória começa vazia no
    /// momento do gesto e voltar o disco não toca nada.
    ///
    /// O índice é o tempo da **faixa**, não do deck: assim um seek — que troca
    /// o deck, e é o que acontece toda vez que se solta o disco — não joga
    /// fora o que já estava guardado.
    fn remember(&mut self, at: u64, buf: &[f32]) {
        let frames = (buf.len() / 2) as u64;
        if frames == 0 || self.memory.is_empty() {
            return;
        }
        let start = at.saturating_sub(frames);
        // Tocando de novo um trecho que a memória já tem (é o que acontece
        // depois de voltar o disco e soltar): não há o que guardar, e
        // reescrever atropelaria o mais novo.
        if at <= self.head && start >= self.oldest() {
            return;
        }
        // Pulou para outra parte da música: o guardado não serve de passado.
        if start > self.head || at < self.oldest() {
            self.filled = 0;
            self.head = start;
        }
        self.write(at, buf);
    }

    /// Ganho da agulha: some quando o disco está parado na mão ou girando
    /// rápido demais para o som querer dizer alguma coisa.
    fn needle(&self) -> f32 {
        let s = self.speed.abs();
        let slow = (s / VINYL_MIN_SPEED).clamp(0.0, 1.0);
        if !self.max.is_finite() {
            return slow;
        }
        let from = self.max * VINYL_FADE_AT;
        let fast = ((self.max - s) / (self.max - from)).clamp(0.0, 1.0);
        slow * fast
    }

    /// Puxa do deck até a memória cobrir o frame `upto`. `false` = o deck
    /// secou (rede atrasada ou fim da faixa).
    fn fill_to(&mut self, slot: &mut Slot, upto: u64) -> bool {
        while self.pull_at <= upto {
            // Em pedaços, não frame a frame: isto roda dentro do callback de
            // áudio, e o que sobra vai para a memória de qualquer jeito.
            let want = ((upto + 1 - self.pull_at) as usize).clamp(BLOCK / 4, BLOCK);
            let got = slot.pull_raw(&mut self.tmp, want);
            if got == 0 {
                return false;
            }
            self.pull_at += got as u64;
            let end = self.pull_at;
            let tmp = std::mem::take(&mut self.tmp);
            self.write(end, &tmp[..got * 2]);
            self.tmp = tmp;
        }
        true
    }

    /// Escreve `n` frames girados em `out`.
    fn render(&mut self, slot: &mut Slot, out: &mut [f32], n: usize) {
        let cap = self.frames() as u64;
        for i in 0..n {
            self.speed += (self.target - self.speed).clamp(-self.step, self.step);
            let need = self.pos as u64 + 1;
            // Acabou o que dava para decodificar: a agulha encosta na beirada
            // e espera ali. Sem isso, um giro muito rápido a jogaria para um
            // ponto que não existe e ela ficaria presa lá mesmo depois de
            // chegar mais áudio.
            let dry = need >= self.head && !self.fill_to(slot, need);
            if dry {
                self.pos = self.pos.min(self.head.saturating_sub(1) as f64);
            }
            // Puxar do deck joga o mais antigo fora: a agulha não passa disso.
            self.pos = self.pos.max(self.oldest() as f64);
            // Voltando e já no mais antigo que a memória guarda: daqui não dá.
            // Segurar a mesma amostra daria um zumbido, não som de disco.
            let wall = self.speed < 0.0 && self.pos <= self.oldest() as f64;
            let want = if dry || wall { 0.0 } else { self.needle() };
            self.gain += (want - self.gain).clamp(-self.gain_step, self.gain_step);

            let whole = self.pos as u64;
            let frac = (self.pos - whole as f64) as f32;
            let a = (whole % cap) as usize * 2;
            let b = ((whole + 1) % cap) as usize * 2;
            let g = self.gain;
            let (a0, a1) = (from_i16(self.memory[a]), from_i16(self.memory[a + 1]));
            let (b0, b1) = (from_i16(self.memory[b]), from_i16(self.memory[b + 1]));
            out[i * 2] = (a0 + (b0 - a0) * frac) * g;
            out[i * 2 + 1] = (a1 + (b1 - a1) * frac) * g;
            if !dry {
                self.pos = (self.pos + self.speed as f64).max(self.oldest() as f64);
            }
        }
        // Com o disco na mão, a posição tocada é onde a agulha está.
        let sh = &slot.src.shared;
        sh.consumed.store(sh.consumed_for(self.pos as u64), Ordering::Relaxed);
    }
}

struct ActiveTransition {
    from: Slot,
    kind: Transition,
    pos: u64,
    len: u64,
}

impl ActiveTransition {
    /// No eco e no corte, passado o ponto da troca, a música já é de B: o que
    /// falta de A é a cauda do eco, que vem da linha de atraso e segue mesmo
    /// com A no fim do arquivo (a saída fica no fim da música, sem folga para
    /// a cauda). Os outros estilos fecham quando A acaba, para B não ficar
    /// presa numa curva de volume sem ninguém do outro lado.
    fn outlives_from(&self) -> bool {
        match &self.kind {
            Transition::Automix(e) => matches!(e.style, MixStyle::Echo | MixStyle::Cut) && self.pos >= e.swap_at,
            _ => false,
        }
    }

    /// Volume que as curvas dão agora a (A, B) — as mesmas do render.
    fn vols(&self, rate: u32) -> (f32, f32) {
        let len_f = self.len.max(1) as f32;
        let t = self.pos as f32 / len_f;
        match &self.kind {
            Transition::Crossfade { .. } => (smooth_out(t), smooth_in(t)),
            Transition::Automix(e) => {
                let s = e.swap_at as f32 / len_f;
                let b = (e.beat as f32 / len_f).max(1e-4);
                let fade = (0.02 * rate as f32 / len_f).max(1e-6);
                let a = if e.mute_from { 0.0 } else { outgoing_vol(e.style, t, s, fade) };
                (a, incoming_vol(e.style, t, s, b))
            }
            _ => (1.0, 1.0),
        }
    }
}

pub struct Mixer {
    cmd_rx: rtrb::Consumer<MixerCmd>,
    ev_tx: rtrb::Producer<MixerEvent>,
    pub shared: Arc<MixerShared>,
    rate: u32,
    current: Option<Slot>,
    next: Option<(Slot, Transition)>,
    transition: Option<ActiveTransition>,
    fading: [Option<Slot>; 4],
    paused: bool,
    run_gain: Ramp,
    volume: Ramp,
    buffering: bool,
    scratch: Vec<f32>,
    vinyl: Vinyl,
    eq: Equalizer,
}

/// Áudio já decodificado que a próxima precisa ter para a transição começar
/// sem engasgo (a rede pode oscilar no meio da mixagem).
const CUSHION_SECS: f32 = 0.5;

impl Mixer {
    pub fn new(rate: u32, cmd_rx: rtrb::Consumer<MixerCmd>, ev_tx: rtrb::Producer<MixerEvent>) -> Self {
        Self {
            cmd_rx,
            ev_tx,
            shared: Arc::new(MixerShared::default()),
            rate,
            current: None,
            next: None,
            transition: None,
            fading: [None, None, None, None],
            paused: false,
            run_gain: Ramp::new(1.0),
            volume: Ramp::new(1.0),
            buffering: false,
            scratch: vec![0.0; BLOCK * 2],
            vinyl: Vinyl::new(rate),
            eq: Equalizer::new(),
        }
    }

    pub fn rate(&self) -> u32 {
        self.rate
    }

    pub fn set_rate(&mut self, rate: u32) {
        self.rate = rate;
        let s = self.eq.settings;
        self.eq.configure(s, rate);
        // Sem trocar o `Vinyl`: o buffer da memória do disco tem que
        // sobreviver à reabertura da saída — ver [`Vinyl::set_rate`].
        self.vinyl.set_rate(rate);
    }

    /// Frames que a memória do disco comporta (o motor confere depois de uma
    /// troca de taxa: a mesma quantidade de frames vale outros tantos
    /// segundos).
    pub fn vinyl_frames(&self) -> usize {
        self.vinyl.frames()
    }

    fn ms(&self, ms: u32) -> u32 {
        self.rate * ms / 1000
    }

    fn emit(&mut self, ev: MixerEvent) {
        // Se a fila encher, o evento se perde (e um Garbage é destruído aqui mesmo).
        let _ = self.ev_tx.push(ev);
    }

    fn trash(&mut self, slot: Slot) {
        self.emit(MixerEvent::Garbage(slot.src));
    }

    fn fade_out(&mut self, mut slot: Slot) {
        slot.fade.set(0.0, self.ms(25));
        if let Some(free) = self.fading.iter_mut().find(|f| f.is_none()) {
            *free = Some(slot);
        } else {
            self.trash(slot);
        }
    }

    /// Larga a transição no meio (troca, seek, stop). Durante ela o volume vem
    /// das curvas e o `fade` dos decks fica em 1: sem isto o fade-out partiria
    /// do volume cheio (estalo) e o motor seguiria acordando a cada 20 ms.
    fn drop_transition(&mut self) {
        let Some(mut tr) = self.transition.take() else { return };
        self.shared.transitioning.store(false, Ordering::Relaxed);
        let (a, b) = tr.vols(self.rate);
        tr.from.fade = Ramp::new(a * tr.from.fade.v);
        if let Some(cur) = self.current.as_mut() {
            cur.fade = Ramp::new(b * cur.fade.v);
        }
        self.fade_out(tr.from);
    }

    fn drain_commands(&mut self) {
        while let Ok(cmd) = self.cmd_rx.pop() {
            match cmd {
                MixerCmd::Play(src) => {
                    let token = src.shared.token;
                    self.drop_transition();
                    if let Some(cur) = self.current.take() {
                        self.fade_out(cur);
                    }
                    if let Some((n, _)) = self.next.take() {
                        self.trash(n);
                    }
                    self.current = Some(Slot::new(src, true, self.ms(5)));
                    self.vinyl.forget();
                    self.paused = false;
                    self.run_gain.set(1.0, self.ms(5));
                    self.shared.current.store(token, Ordering::Relaxed);
                    self.shared.playing.store(true, Ordering::Relaxed);
                    self.emit(MixerEvent::Started(token));
                }
                MixerCmd::ReplaceCurrent(src) => {
                    let token = src.shared.token;
                    self.drop_transition();
                    if let Some(cur) = self.current.take() {
                        self.fade_out(cur);
                    }
                    // Seek: outro deck, mas a mesma música — a memória do
                    // disco continua valendo, porque é indexada pelo tempo dela.
                    self.current = Some(Slot::new(src, true, self.ms(10)));
                    self.vinyl.active = false;
                    self.shared.current.store(token, Ordering::Relaxed);
                    self.emit(MixerEvent::Replaced(token));
                }
                MixerCmd::SetNext(src, kind) => {
                    if let Some((n, _)) = self.next.take() {
                        self.trash(n);
                    }
                    self.next = src.map(|s| (Slot::new(s, false, 0), kind));
                }
                MixerCmd::Pause => {
                    self.paused = true;
                    self.run_gain.set(0.0, self.ms(12));
                    self.shared.playing.store(false, Ordering::Relaxed);
                }
                MixerCmd::Resume => {
                    if self.current.is_some() {
                        self.paused = false;
                        self.run_gain.set(1.0, self.ms(12));
                        self.shared.playing.store(true, Ordering::Relaxed);
                    }
                }
                MixerCmd::Stop => {
                    self.drop_transition();
                    if let Some(cur) = self.current.take() {
                        self.fade_out(cur);
                    }
                    if let Some((n, _)) = self.next.take() {
                        self.trash(n);
                    }
                    self.vinyl.forget();
                    self.paused = false;
                    self.run_gain.set(1.0, 0);
                    self.shared.current.store(0, Ordering::Relaxed);
                    self.shared.playing.store(false, Ordering::Relaxed);
                    self.emit(MixerEvent::Stopped);
                }
                MixerCmd::SetVolume(v) => {
                    let frames = self.ms(30);
                    self.volume.set(v.clamp(0.0, 2.0), frames);
                }
                MixerCmd::SetEq(s) => {
                    let rate = self.rate;
                    self.eq.configure(s, rate);
                }
                MixerCmd::VinylMemory(nova) => {
                    // O buffer velho vai embora pela fila de lixo: no callback
                    // de áudio não se libera memória.
                    let velha = std::mem::replace(&mut self.vinyl.memory, *nova);
                    self.vinyl.filled = 0;
                    if !velha.is_empty() {
                        self.emit(MixerEvent::VinylTrash(velha));
                    }
                }
                MixerCmd::Vinyl(spin) => match spin {
                    Some(spin) => {
                        if !self.vinyl.active {
                            // Pega o disco onde a faixa está (só depois do
                            // pré-eco: antes dele a posição ainda não vale).
                            match self.current.as_ref() {
                                Some(cur) if !cur.skip_lead => {
                                    self.vinyl.grab(cur.src.shared.native_position());
                                }
                                _ => {}
                            }
                        }
                        self.vinyl.max = spin.limit();
                        self.vinyl.target = spin.speed.clamp(-self.vinyl.max, self.vinyl.max);
                    }
                    None => self.vinyl.active = false,
                },
            }
        }
    }

    /// A próxima já tem áudio decodificado para aguentar o começo da
    /// transição? (ou terminou de decodificar: faixa curta)
    fn next_has_cushion(&self) -> bool {
        let Some((next, _)) = self.next.as_ref() else { return false };
        next.src.shared.eof.load(Ordering::Acquire) || next.src.ring.slots() >= (self.rate as f32 * CUSHION_SECS) as usize * 2
    }

    /// Duração da sobreposição para a transição pendente, se já dá pra decidir.
    fn pending_overlap(&self) -> Option<u64> {
        let cur = self.current.as_ref()?;
        let (next, kind) = self.next.as_ref()?;
        if !next.src.shared.ready.load(Ordering::Acquire) || next.src.shared.failed.load(Ordering::Acquire) {
            return None;
        }
        // Mixar com a próxima quase vazia engasga no meio: espera o fôlego.
        if matches!(kind, Transition::Automix(_) | Transition::Crossfade { .. }) && !self.next_has_cushion() {
            return None;
        }
        match kind {
            Transition::Cut => None,
            Transition::Automix(exec) => Some(exec.len.max(1)),
            Transition::Gapless => {
                // Só com o total exato (produtora terminou).
                if !cur.src.shared.eof.load(Ordering::Acquire) {
                    return None;
                }
                let tail = cur.src.shared.tail.load(Ordering::Relaxed);
                let lead = next.src.shared.lead_in.load(Ordering::Relaxed);
                Some(tail + lead).filter(|l| *l > 0)
            }
            Transition::Crossfade { frames } => {
                let mut len = *frames;
                // No máximo um terço de cada lado: até a faixa curta toca um
                // terço sozinha (com metade na entrada, a saída vinha colada).
                for total in [&next.src.shared.total_frames, &cur.src.shared.total_frames] {
                    let total = total.load(Ordering::Relaxed);
                    if total != super::deck::UNKNOWN {
                        len = len.min(total / 3);
                    }
                }
                Some(len).filter(|l| *l > 0)
            }
        }
    }

    fn frames_until_transition(&self) -> Option<(u64, u64)> {
        if self.transition.is_some() {
            return None;
        }
        let len = self.pending_overlap()?;
        let cur = self.current.as_ref()?;
        if let Some((_, Transition::Automix(exec))) = self.next.as_ref() {
            // Começa quando A chega no frame planejado (na linha do tempo original).
            let sh = &cur.src.shared;
            // Já passou do ponto (a próxima ficou pronta tarde, ou um seek pulou
            // o ponto): mixar agora deixaria as batidas fora do lugar. Sem
            // transição, a próxima entra num corte no fim da faixa (`advance`).
            // A partida no ponto é exata (o render corta o bloco nele); a folga
            // de 2 blocos é porque a próxima ficar pronta só é vista entre um
            // bloco e outro (até 1 de atraso), e ~20 ms ainda não embola o bumbo.
            if sh.native_position() > exec.start_native + 2 * BLOCK as u64 {
                return None;
            }
            let start_frame = sh.start_frame.load(Ordering::Relaxed);
            let lead = sh.lead_in.load(Ordering::Relaxed);
            let target = lead + sh.native_to_played(exec.start_native.saturating_sub(start_frame));
            let consumed = sh.consumed.load(Ordering::Relaxed);
            return Some((target.saturating_sub(consumed), len));
        }
        let remaining = cur.src.remaining()?;
        let len = len.min(remaining);
        Some((remaining.saturating_sub(len), len))
    }

    fn start_transition(&mut self, len: u64) {
        let Some((mut next, kind)) = self.next.take() else { return };
        let Some(from) = self.current.take() else {
            self.next = Some((next, kind));
            return;
        };
        // No gapless o pré-eco da próxima é parte da soma; no crossfade entra já no início nominal.
        next.skip_lead = !kind.is_gapless();
        next.fx = SlotFx::default();
        let token = next.token();
        self.current = Some(next);
        self.transition = Some(ActiveTransition { from, kind, pos: 0, len });
        self.shared.current.store(token, Ordering::Relaxed);
        self.shared.transitioning.store(true, Ordering::Relaxed);
        self.emit(MixerEvent::Started(token));
    }

    /// Renderiza `out` (estéreo intercalado).
    pub fn render(&mut self, out: &mut [f32]) {
        self.drain_commands();
        out.fill(0.0);
        let frames = out.len() / 2;
        let mut done = 0;
        while done < frames {
            let mut n = (frames - done).min(BLOCK);
            if self.paused && self.run_gain.settled_at(0.0) {
                break;
            }
            // Com o disco na mão a faixa não troca nem acaba: a agulha está
            // onde o dedo deixou, e o anel do deck pode estar seco sem a
            // música ter terminado.
            if !self.vinyl.active {
                if let Some((until, len)) = self.frames_until_transition() {
                    if until == 0 {
                        self.start_transition(len);
                    } else if (until as usize) < n {
                        n = until as usize;
                    }
                }
                // Troca sem sobreposição: o bloco termina exatamente no fim da
                // faixa, pra próxima começar no frame seguinte (sem zeros no meio).
                if self.transition.is_none() {
                    if let Some(cur) = self.current.as_ref() {
                        if cur.src.shared.eof.load(Ordering::Acquire) && !cur.skip_lead {
                            let left = cur.src.ring.slots() / 2;
                            if left > 0 && left < n {
                                n = left;
                            }
                        }
                    }
                }
            }
            self.render_block(&mut out[done * 2..(done + n) * 2], n);
            self.after_block();
            done += n;
        }
    }

    fn render_block(&mut self, block: &mut [f32], n: usize) {
        let mut underrun = false;
        let rate = self.rate;
        let scratch = &mut self.scratch;

        if let Some(cur) = self.current.as_mut() {
            if self.vinyl.active {
                self.vinyl.render(cur, scratch, n);
            } else {
                let got = cur.pull(scratch, n);
                if got < n && !cur.src.shared.eof.load(Ordering::Acquire) {
                    underrun = true;
                }
                // O disco vai guardando o que passou mesmo sem ninguém na mão:
                // é o que dá para voltar quando a mão chegar.
                let at = cur.src.shared.native_position();
                self.vinyl.remember(at, &scratch[..got * 2]);
            }
            let gain = cur.src.gain;
            match &self.transition {
                Some(tr) if matches!(tr.kind, Transition::Crossfade { .. }) => {
                    for i in 0..n {
                        let t = (tr.pos + i as u64) as f32 / tr.len as f32;
                        let g = gain * cur.fade.tick() * smooth_in(t);
                        block[i * 2] += scratch[i * 2] * g;
                        block[i * 2 + 1] += scratch[i * 2 + 1] * g;
                    }
                }
                Some(tr) if matches!(tr.kind, Transition::Automix(_)) => {
                    let Transition::Automix(exec) = &tr.kind else { unreachable!() };
                    automix_incoming(cur, exec, tr.pos, tr.len, &mut scratch[..n * 2], rate);
                    for i in 0..n {
                        let g = gain * cur.fade.tick();
                        block[i * 2] += scratch[i * 2] * g;
                        block[i * 2 + 1] += scratch[i * 2 + 1] * g;
                    }
                }
                _ => {
                    // Transição de eco esperando: a linha de atraso já vai
                    // guardando a música, para a primeira repetição sair no
                    // lugar dela quando a troca chegar (senão fica um buraco).
                    if let Some((_, Transition::Automix(exec))) = self.next.as_mut() {
                        prime_echo(exec, &scratch[..n * 2]);
                    }
                    for i in 0..n {
                        let g = gain * cur.fade.tick();
                        block[i * 2] += scratch[i * 2] * g;
                        block[i * 2 + 1] += scratch[i * 2 + 1] * g;
                    }
                }
            }
        }

        if let Some(tr) = self.transition.as_mut() {
            tr.from.pull(scratch, n);
            let gain = tr.from.src.gain;
            match &mut tr.kind {
                Transition::Automix(exec) => {
                    let (pos, len) = (tr.pos, tr.len);
                    automix_outgoing(&mut tr.from, exec, pos, len, &mut scratch[..n * 2], rate);
                    for i in 0..n {
                        let g = gain * tr.from.fade.tick();
                        block[i * 2] += scratch[i * 2] * g;
                        block[i * 2 + 1] += scratch[i * 2 + 1] * g;
                    }
                }
                kind => {
                    let crossfade = matches!(kind, Transition::Crossfade { .. });
                    for i in 0..n {
                        let curve = if crossfade {
                            smooth_out((tr.pos + i as u64) as f32 / tr.len as f32)
                        } else {
                            1.0
                        };
                        let g = gain * tr.from.fade.tick() * curve;
                        block[i * 2] += scratch[i * 2] * g;
                        block[i * 2 + 1] += scratch[i * 2 + 1] * g;
                    }
                }
            }
            tr.pos += n as u64;
        }

        for slot in self.fading.iter_mut().flatten() {
            slot.pull(scratch, n);
            let gain = slot.src.gain;
            for i in 0..n {
                let g = gain * slot.fade.tick();
                block[i * 2] += scratch[i * 2] * g;
                block[i * 2 + 1] += scratch[i * 2 + 1] * g;
            }
        }

        self.eq.process(block);
        for i in 0..n {
            let g = self.volume.tick() * self.run_gain.tick();
            block[i * 2] = soft_clip(block[i * 2] * g);
            block[i * 2 + 1] = soft_clip(block[i * 2 + 1] * g);
        }

        if underrun != self.buffering {
            self.buffering = underrun;
            self.shared.buffering.store(underrun, Ordering::Relaxed);
            self.emit(MixerEvent::Buffering(underrun));
        }
    }

    fn after_block(&mut self) {
        if !self.vinyl.active {
            self.advance();
        }
        for i in 0..self.fading.len() {
            let done = self.fading[i]
                .as_ref()
                .is_some_and(|s| s.fade.settled_at(0.0) || s.src.exhausted());
            if done {
                if let Some(s) = self.fading[i].take() {
                    self.trash(s);
                }
            }
        }
    }

    /// Fecha a transição que terminou e passa para a próxima faixa.
    fn advance(&mut self) {
        let transition_done = self
            .transition
            .as_ref()
            .is_some_and(|tr| tr.pos >= tr.len || (tr.from.src.exhausted() && !tr.outlives_from()));
        if transition_done {
            if let Some(tr) = self.transition.take() {
                // Terminou antes da hora (faixa mais curta que o estimado): evita salto de volume.
                if tr.pos < tr.len {
                    if let Some(cur) = self.current.as_mut() {
                        cur.fade = Ramp::new(tr.vols(self.rate).1 * cur.fade.v);
                        cur.fade.set(1.0, self.rate / 20);
                    }
                }
                let token = tr.from.token();
                self.emit(MixerEvent::Finished(token));
                self.trash(tr.from);
                self.shared.transitioning.store(false, Ordering::Relaxed);
            }
        }

        let exhausted = self.transition.is_none() && self.current.as_ref().is_some_and(|c| c.src.exhausted());
        if exhausted {
            if let Some(old) = self.current.take() {
                let token = old.token();
                self.emit(MixerEvent::Finished(token));
                self.trash(old);
            }
            if let Some((mut next, kind)) = self.next.take() {
                // Passou para a próxima música: o disco não tem esse passado.
                self.vinyl.forget();
                next.skip_lead = !kind.is_gapless();
                let token = next.token();
                self.shared.current.store(token, Ordering::Relaxed);
                self.current = Some(next);
                self.emit(MixerEvent::Started(token));
            } else {
                self.shared.current.store(0, Ordering::Relaxed);
                self.shared.playing.store(false, Ordering::Relaxed);
                self.emit(MixerEvent::Stopped);
            }
        }
    }
}

/// Curvas de cada estilo (t de 0 a 1 ao longo da transição).
fn smooth_in(x: f32) -> f32 {
    (x.clamp(0.0, 1.0) * FRAC_PI_2).sin()
}

fn smooth_out(x: f32) -> f32 {
    (x.clamp(0.0, 1.0) * FRAC_PI_2).cos()
}

const FX_STEP: usize = 32;

/// Faixa que entra (B): volume, grave cortado até a troca, passa-baixas no filtro.
fn automix_incoming(slot: &mut Slot, e: &AutomixExec, pos: u64, len: u64, buf: &mut [f32], rate: u32) {
    let len_f = len.max(1) as f32;
    let s = e.swap_at as f32 / len_f;
    let b = (e.beat as f32 / len_f).max(1e-4);
    let frames = buf.len() / 2;
    if !slot.fx.bass_ready {
        slot.fx.bass.set(180.0, rate);
        slot.fx.bass_ready = true;
    }
    for i in 0..frames {
        let t = (pos + i as u64) as f32 / len_f;
        let (l, r) = (buf[i * 2], buf[i * 2 + 1]);
        let (mut l2, mut r2);
        let vol = incoming_vol(e.style, t, s, b);
        match e.style {
            MixStyle::BassSwap | MixStyle::Auto => {
                let kill = if t < s { 1.0 } else { (1.0 - (t - s) / b).clamp(0.0, 1.0) };
                let (lo_l, _) = slot.fx.bass.run(l, 0);
                let (lo_r, _) = slot.fx.bass.run(r, 1);
                l2 = l - kill * lo_l;
                r2 = r - kill * lo_r;
            }
            MixStyle::Filter => {
                if i % FX_STEP == 0 {
                    let x = (t / 0.7).clamp(0.0, 1.0);
                    slot.fx.sweep.set(300.0 * (66.0f32).powf(x), rate);
                }
                l2 = slot.fx.sweep.run(l, 0).0;
                r2 = slot.fx.sweep.run(r, 1).0;
                if t >= 0.7 {
                    // Filtro já aberto: passa direto (sem mudar a cor no fim).
                    let w = ((t - 0.7) / 0.1).clamp(0.0, 1.0);
                    l2 = l2 * (1.0 - w) + l * w;
                    r2 = r2 * (1.0 - w) + r * w;
                }
            }
            MixStyle::Echo | MixStyle::Blend | MixStyle::Cut => {
                l2 = l;
                r2 = r;
            }
        }
        buf[i * 2] = l2 * vol;
        buf[i * 2 + 1] = r2 * vol;
    }
}

/// Volume de B no ponto `t` da transição, por estilo.
fn incoming_vol(style: MixStyle, t: f32, s: f32, b: f32) -> f32 {
    match style {
        MixStyle::BassSwap | MixStyle::Auto => if t < 0.25 { smooth_in(t / 0.25) } else { 1.0 },
        MixStyle::Filter => if t < 0.3 { smooth_in(t / 0.3) } else { 1.0 },
        MixStyle::Echo => if t < s { 0.0 } else { smooth_in((t - s) / b) },
        MixStyle::Blend | MixStyle::Cut => smooth_in(t),
    }
}

/// Volume de A no ponto `t`; no eco é o da música seca (a cauda vem da
/// linha de atraso, por fora deste volume).
fn outgoing_vol(style: MixStyle, t: f32, s: f32, echo_fade: f32) -> f32 {
    match style {
        MixStyle::BassSwap | MixStyle::Auto => if t < s { 1.0 } else { smooth_out((t - s) / (1.0 - s).max(1e-4)) },
        MixStyle::Filter => if t < 0.7 { 1.0 } else { smooth_out((t - 0.7) / 0.3) },
        MixStyle::Echo => if t < s { 1.0 } else { (1.0 - (t - s) / echo_fade).clamp(0.0, 1.0) },
        MixStyle::Blend | MixStyle::Cut => smooth_out(t),
    }
}

/// Faixa que sai (A): volume, grave cortado depois da troca, passa-altas, eco.
/// Guarda a música na linha de atraso do eco antes da transição começar.
fn prime_echo(e: &mut AutomixExec, buf: &[f32]) {
    if e.style != MixStyle::Echo || e.echo_buf.is_empty() {
        return;
    }
    let frames = e.echo_buf.len() / 2;
    for i in 0..buf.len() / 2 {
        let w = e.echo_pos % frames;
        e.echo_buf[w * 2] = buf[i * 2];
        e.echo_buf[w * 2 + 1] = buf[i * 2 + 1];
        e.echo_pos = w + 1;
    }
}

fn automix_outgoing(
    slot: &mut Slot,
    e: &mut AutomixExec,
    pos: u64,
    len: u64,
    buf: &mut [f32],
    rate: u32,
) {
    let len_f = len.max(1) as f32;
    let s = e.swap_at as f32 / len_f;
    let b = (e.beat as f32 / len_f).max(1e-4);
    let frames = buf.len() / 2;
    if !slot.fx.bass_ready {
        slot.fx.bass.set(180.0, rate);
        slot.fx.bass_ready = true;
    }
    let echo_frames = (e.echo_buf.len() / 2).max(1);
    let delay = (e.beat as usize).clamp(1, echo_frames - 1);
    let fade = (0.02 * rate as f32 / len_f).max(1e-6);
    for i in 0..frames {
        let t = (pos + i as u64) as f32 / len_f;
        let (l, r) = (buf[i * 2], buf[i * 2 + 1]);
        let (mut l2, mut r2) = (l, r);
        let mut vol = outgoing_vol(e.style, t, s, fade);
        match e.style {
            MixStyle::BassSwap | MixStyle::Auto => {
                let kill = if t < s { 0.0 } else { ((t - s) / b).clamp(0.0, 1.0) };
                let (lo_l, _) = slot.fx.bass.run(l, 0);
                let (lo_r, _) = slot.fx.bass.run(r, 1);
                l2 = l - kill * lo_l;
                r2 = r - kill * lo_r;
            }
            MixStyle::Filter => {
                if i % FX_STEP == 0 {
                    slot.fx.sweep.set(20.0 * (100.0f32).powf(t.clamp(0.0, 1.0)), rate);
                }
                l2 = slot.fx.sweep.run(l, 0).1;
                r2 = slot.fx.sweep.run(r, 1).1;
            }
            MixStyle::Echo => {
                // Antes do corte (t < s): a música toca normal e vai enchendo a
                // linha de atraso. No corte: some em 20 ms e o que continua é a
                // linha, repetindo a última batida e sumindo (0,55 por
                // repetição). Sem esse "pré-rolo", a primeira repetição só
                // viria uma batida depois e ficava um buraco no meio da troca.
                let dry = vol;
                let echoing = t >= s;
                if !e.echo_buf.is_empty() {
                    let w = e.echo_pos % echo_frames;
                    let rd = (w + echo_frames - delay) % echo_frames;
                    let (dl, dr) = (e.echo_buf[rd * 2], e.echo_buf[rd * 2 + 1]);
                    // Grava a música antes do corte; depois, só a realimentação.
                    let (wl, wr) = if echoing { (dl * 0.55, dr * 0.55) } else { (l, r) };
                    e.echo_buf[w * 2] = wl;
                    e.echo_buf[w * 2 + 1] = wr;
                    e.echo_pos = w + 1;
                    let wet = if echoing { 0.8 } else { 0.0 };
                    l2 = l * dry + dl * wet;
                    r2 = r * dry + dr * wet;
                } else {
                    l2 = l * dry;
                    r2 = r * dry;
                }
                vol = 1.0;
            }
            MixStyle::Blend | MixStyle::Cut => {}
        }
        let m = if e.mute_from { 0.0 } else { vol };
        buf[i * 2] = l2 * m;
        buf[i * 2 + 1] = r2 * m;
    }
}

#[inline]
fn soft_clip(x: f32) -> f32 {
    let a = x.abs();
    if a <= 0.9 {
        x
    } else {
        (0.9 + 0.1 * ((a - 0.9) / 0.1).tanh()).copysign(x)
    }
}

#[cfg(test)]
mod eq_tests {
    use super::*;

    /// Resposta do equalizador a uma senoide (dB).
    fn gain_at(freq: f32, s: EqSettings) -> f32 {
        let rate = 48000;
        let mut eq = Equalizer::new();
        eq.configure(s, rate);
        let n = rate as usize;
        let mut buf: Vec<f32> = (0..n)
            .flat_map(|i| {
                let v = (2.0 * std::f32::consts::PI * freq * i as f32 / rate as f32).sin() * 0.1;
                [v, v]
            })
            .collect();
        eq.process(&mut buf);
        let tail = &buf[n..];
        let rms = (tail.iter().map(|x| x * x).sum::<f32>() / tail.len() as f32).sqrt();
        20.0 * (rms / (0.1 / std::f32::consts::SQRT_2)).log10()
    }

    #[test]
    fn bands_hit_their_gain() {
        let mut g = [0.0; 10];
        g[2] = 6.0; // 125 Hz
        g[7] = -6.0; // 4 kHz
        let s = EqSettings { enabled: true, preamp_db: 0.0, gains_db: g };
        assert!((gain_at(125.0, s) - 6.0).abs() < 0.7, "{}", gain_at(125.0, s));
        assert!((gain_at(4000.0, s) + 6.0).abs() < 0.7, "{}", gain_at(4000.0, s));
        assert!(gain_at(1000.0, s).abs() < 1.0);
        let off = EqSettings { enabled: false, ..s };
        assert!(gain_at(125.0, off).abs() < 0.01);
    }
}

#[cfg(test)]
mod vinyl_tests {
    use super::*;
    use crate::engine::deck::DeckShared;

    /// Sinal de teste: dente de serra de 1000 frames, dentro da faixa de
    /// áudio. A memória guarda em 16 bits, então valor fora de ±2 seria
    /// ceifado e passo menor que 1/16384 sumiria — uma rampa longa não serve.
    /// Como é linear dentro do dente, dá para conferir a agulha na casa
    /// decimal (desde que o trecho testado não passe por cima da emenda).
    fn sample(i: u64) -> f32 {
        (i % 1000) as f32 / 1000.0 - 0.5
    }

    /// Quanto a amostra pode andar: 1/16384 da quantização, com folga.
    const TOL: f32 = 1e-3;

    /// Agulha com memória para `frames` frames (a taxa só decide as rampas).
    /// No app quem manda a memória é o motor, do tamanho da faixa.
    fn agulha(frames: usize) -> Vinyl {
        let mut v = Vinyl::new(48000);
        v.memory = vec![0i16; frames * 2];
        v
    }

    fn ramp_slot(frames: usize) -> (rtrb::Producer<f32>, Slot) {
        ramp_slot_cap(frames, frames)
    }

    /// Anel com espaço para `cap` frames, mas só `fill` já decodificados: o
    /// resto chega depois, como a produtora do deck faria.
    fn ramp_slot_cap(cap: usize, fill: usize) -> (rtrb::Producer<f32>, Slot) {
        let (mut p, c) = rtrb::RingBuffer::<f32>::new(cap * 2);
        feed(&mut p, 0, fill);
        let shared = DeckShared::new(1, 48000);
        (p, Slot::new(Box::new(DeckSource { shared, ring: c, gain: 1.0 }), false, 0))
    }

    fn feed(p: &mut rtrb::Producer<f32>, from: usize, frames: usize) {
        for i in from..from + frames {
            p.push(sample(i as u64)).unwrap();
            p.push(-sample(i as u64)).unwrap();
        }
    }

    /// A agulha voltou a tocar? (com a rampa de ganho, o som volta alguns
    /// frames depois do motivo dele.)
    fn voltou(out: &[f32]) -> bool {
        out[out.len() - 200..].iter().any(|x| *x != 0.0)
    }

    /// Reprodução normal, com ninguém no disco: é assim que a memória enche.
    fn normal(v: &mut Vinyl, slot: &mut Slot, n: usize) {
        let mut buf = vec![0.0; n * 2];
        let got = slot.pull(&mut buf, n);
        v.remember(slot.src.shared.native_position(), &buf[..got * 2]);
    }

    fn play(v: &mut Vinyl, slot: &mut Slot, n: usize) -> Vec<f32> {
        let mut out = vec![0.0; n * 2];
        v.render(slot, &mut out, n);
        out
    }

    /// A agulha calou de vez? (o ganho desce em rampa, não de uma vez: o
    /// silêncio chega alguns frames depois do motivo dele.)
    fn calou(out: &[f32]) -> bool {
        out[out.len() - 200..].iter().all(|x| *x == 0.0)
    }

    fn at(v: &Vinyl, slot: &Slot) -> u64 {
        let _ = v;
        slot.src.shared.consumed.load(Ordering::Relaxed)
    }

    #[test]
    fn na_velocidade_normal_sai_o_mesmo_audio() {
        let (_p, mut slot) = ramp_slot(2000);
        let mut v = agulha(576000);
        v.grab(0);
        let out = play(&mut v, &mut slot, 100);
        for i in 0..100 {
            let esperado = sample(i as u64);
            assert!((out[i * 2] - esperado).abs() < TOL, "frame {i}: {}", out[i * 2]);
            assert!((out[i * 2 + 1] + esperado).abs() < TOL);
        }
        assert_eq!(at(&v, &slot), 100);
    }

    #[test]
    fn o_disco_ja_tem_passado_quando_a_mao_pega_nele() {
        let (_p, mut slot) = ramp_slot(4000);
        let mut v = agulha(576000);
        // Tocou normal, sem ninguém no disco.
        normal(&mut v, &mut slot, 500);
        let at = at(&v, &slot);
        assert_eq!(at, 500);
        // Pega e volta na hora: tem que tocar, sem precisar adiantar antes.
        v.grab(at);
        v.target = -1.0;
        v.speed = -1.0;
        let out = play(&mut v, &mut slot, 100);
        for i in 0..100 {
            let esperado = sample(500 - i as u64);
            assert!((out[i * 2] - esperado).abs() < TOL, "frame {i}: {}", out[i * 2]);
        }
    }

    #[test]
    fn soltar_o_disco_e_pegar_de_novo_nao_joga_a_memoria_fora() {
        // É o que acontece de verdade: soltar dá um seek, que troca o deck.
        // A memória é indexada pelo tempo da música, então continua valendo.
        let (_p, mut slot) = ramp_slot(20000);
        let mut v = agulha(12000);
        for _ in 0..20 {
            normal(&mut v, &mut slot, 500);
        }
        assert_eq!(v.filled, 10000);

        // Gesto: voltou 2 000 frames e soltou.
        v.grab(10000);
        v.target = -1.0;
        v.speed = -1.0;
        play(&mut v, &mut slot, 2000);
        v.active = false;

        // O seek recria o deck em 8 000 e ele volta a tocar dali.
        let (_p2, mut novo) = ramp_slot(20000);
        novo.src.shared.start_frame.store(8000, Ordering::Relaxed);
        for _ in 0..4 {
            normal(&mut v, &mut novo, 500);
        }
        // Nada foi jogado fora: ainda dá para voltar até o começo do que havia.
        // (Passou dos 10 000 porque o gesto adiantou um pedaço do deck.)
        assert!(v.filled >= 10000, "jogou memória fora: {}", v.filled);
        assert_eq!(v.oldest(), 0);
    }

    #[test]
    fn pular_para_outra_parte_da_musica_esquece_o_passado() {
        let (_p, mut slot) = ramp_slot(20000);
        let mut v = agulha(12000);
        for _ in 0..10 {
            normal(&mut v, &mut slot, 500);
        }
        assert_eq!(v.filled, 5000);
        // Seek para bem longe: o guardado não é o passado daquele ponto.
        let (_p2, mut longe) = ramp_slot(20000);
        longe.src.shared.start_frame.store(60000, Ordering::Relaxed);
        normal(&mut v, &mut longe, 500);
        assert_eq!(v.filled, 500);
    }

    #[test]
    fn devagar_estica_o_som_e_anda_menos() {
        let (_p, mut slot) = ramp_slot(2000);
        let mut v = agulha(576000);
        v.grab(0);
        // Sem a rampa de velocidade, para medir só o passo da agulha.
        v.target = 0.5;
        v.speed = 0.5;
        let out = play(&mut v, &mut slot, 100);
        for i in 0..100 {
            // Meia velocidade: a agulha para no meio de dois frames, e o som
            // sai da interpolação entre eles.
            let esperado = (sample(i as u64 / 2) + sample((i as u64 + 1) / 2)) / 2.0;
            assert!((out[i * 2] - esperado).abs() < TOL, "frame {i}: {}", out[i * 2]);
        }
        assert_eq!(at(&v, &slot), 50);
    }

    #[test]
    fn para_tras_toca_de_tras_para_frente_e_a_posicao_volta() {
        let (_p, mut slot) = ramp_slot(2000);
        let mut v = agulha(576000);
        v.grab(0);
        play(&mut v, &mut slot, 200);
        assert_eq!(at(&v, &slot), 200);
        v.target = -1.0;
        v.speed = -1.0;
        let out = play(&mut v, &mut slot, 50);
        for i in 0..50 {
            let esperado = sample(200 - i as u64);
            assert!((out[i * 2] - esperado).abs() < TOL, "frame {i}: {}", out[i * 2]);
        }
        assert_eq!(at(&v, &slot), 150);
    }

    #[test]
    fn disco_parado_e_giro_rapido_demais_nao_fazem_som() {
        let (_p, mut slot) = ramp_slot(2000);
        let mut v = agulha(576000);
        v.grab(0);
        play(&mut v, &mut slot, 100);
        v.target = 0.0;
        v.speed = 0.0;
        assert!(calou(&play(&mut v, &mut slot, 500)), "disco parado fez som");
        v.max = 4.0;
        v.target = v.max;
        v.speed = v.max;
        assert!(calou(&play(&mut v, &mut slot, 500)), "giro rápido demais fez som");
    }

    #[test]
    fn sem_limite_a_agulha_nao_levanta_por_velocidade() {
        let (_p, mut slot) = ramp_slot(4000);
        let mut v = agulha(576000);
        v.grab(0);
        v.max = f32::INFINITY;
        v.target = 20.0;
        v.speed = 20.0;
        let out = play(&mut v, &mut slot, 50);
        assert!(out.iter().any(|x| *x != 0.0), "sem limite ficou mudo assim mesmo");
        // E continua andando 20 frames de música por frame tocado.
        assert_eq!(at(&v, &slot), 50 * 20);
    }

    #[test]
    fn com_limite_alto_ainda_ha_limite() {
        let (_p, mut slot) = ramp_slot(4000);
        let mut v = agulha(576000);
        v.grab(0);
        v.max = 12.0;
        v.target = 12.0;
        v.speed = 12.0;
        assert!(calou(&play(&mut v, &mut slot, 500)));
    }

    #[test]
    fn sem_audio_decodificado_a_agulha_cala_em_vez_de_repetir() {
        let (_p, mut slot) = ramp_slot(10);
        let mut v = agulha(576000);
        v.grab(0);
        let out = play(&mut v, &mut slot, 500);
        assert!(out[0] != 0.0 && out[2] != 0.0);
        assert!(calou(&out), "repetiu o que não tinha");
    }

    #[test]
    fn na_parede_da_memoria_a_agulha_cala_em_vez_de_zumbir() {
        let (_p, mut slot) = ramp_slot(4000);
        // Memória curta de propósito: 400 frames.
        let mut v = agulha(1200);
        v.grab(0);
        play(&mut v, &mut slot, 1000);
        v.target = -1.0;
        v.speed = -1.0;
        let out = play(&mut v, &mut slot, 2000);
        assert!(out[0] != 0.0, "devia ter voltado tocando");
        // Encostou na parede e calou: segurar a mesma amostra seria um zumbido.
        assert!(calou(&out), "zumbiu na parede da memória");
    }

    // ---- Calar é sempre temporário: quando o motivo passa, a agulha volta
    // sozinha, sem o dedo ter que pedir de novo. ----

    #[test]
    fn chegando_mais_audio_a_agulha_volta_sozinha() {
        // Só 10 frames decodificados: seca na hora.
        let (mut p, mut slot) = ramp_slot_cap(4000, 10);
        let mut v = agulha(576000);
        v.grab(0);
        assert!(calou(&play(&mut v, &mut slot, 500)), "devia ter calado ao secar");
        // A produtora entrega mais, e ninguém avisa a agulha.
        feed(&mut p, 10, 1000);
        assert!(voltou(&play(&mut v, &mut slot, 500)), "não voltou sozinha");
    }

    #[test]
    fn saindo_da_parede_da_memoria_a_agulha_volta_sozinha() {
        let (_p, mut slot) = ramp_slot(4000);
        // Memória curta de propósito: 400 frames.
        let mut v = agulha(1200);
        v.grab(0);
        play(&mut v, &mut slot, 1000);
        v.target = -1.0;
        v.speed = -1.0;
        assert!(calou(&play(&mut v, &mut slot, 2000)), "devia ter calado na parede");
        // Virou o disco para frente de novo.
        v.target = 1.0;
        v.speed = 1.0;
        assert!(voltou(&play(&mut v, &mut slot, 500)), "não voltou ao sair da parede");
    }

    #[test]
    fn abaixando_do_limite_a_agulha_volta_sozinha() {
        let (_p, mut slot) = ramp_slot(40000);
        let mut v = agulha(576000);
        v.grab(0);
        v.max = 4.0;
        v.target = 8.0;
        v.speed = 8.0;
        assert!(calou(&play(&mut v, &mut slot, 500)), "devia ter calado acima do limite");
        v.target = 1.0;
        v.speed = 1.0;
        assert!(voltou(&play(&mut v, &mut slot, 500)), "não voltou abaixo do limite");
    }

    #[test]
    fn nao_volta_alem_do_que_a_memoria_guarda() {
        let (_p, mut slot) = ramp_slot(2000);
        // Memória curta de propósito: 100 frames.
        let mut v = agulha(300);
        v.grab(0);
        play(&mut v, &mut slot, 300);
        v.target = -1.0;
        v.speed = -1.0;
        play(&mut v, &mut slot, 1000);
        // Parou no mais antigo que a memória ainda guardava — não voltou ao
        // começo da faixa nem foi ler lixo.
        assert_eq!(at(&v, &slot), v.head - v.frames() as u64);
        assert!(at(&v, &slot) > 300 - v.frames() as u64);
    }
}

/// Testes pelo mixer de verdade: os de cima chamam a agulha direto, então a
/// fiação (comandos, quem guarda o que toca, quem pega o disco) ficava sem
/// rede — e foi nela que os defeitos de voltar o disco moraram.
#[cfg(test)]
mod mixer_vinyl_tests {
    use super::*;
    use crate::engine::deck::DeckShared;

    fn sample(i: u64) -> f32 {
        (i % 1000) as f32 / 1000.0 - 0.5
    }

    struct Bancada {
        mixer: Mixer,
        cmd: rtrb::Producer<MixerCmd>,
        _ev: rtrb::Consumer<MixerEvent>,
        _p: rtrb::Producer<f32>,
    }

    fn bancada(frames: usize, memoria: usize) -> Bancada {
        let (cmd_tx, cmd_rx) = rtrb::RingBuffer::<MixerCmd>::new(32);
        let (ev_tx, ev_rx) = rtrb::RingBuffer::<MixerEvent>::new(64);
        let mut mixer = Mixer::new(48000, cmd_rx, ev_tx);
        let (mut p, c) = rtrb::RingBuffer::<f32>::new(frames * 2);
        for i in 0..frames {
            p.push(sample(i as u64)).unwrap();
            p.push(-sample(i as u64)).unwrap();
        }
        let shared = DeckShared::new(1, 48000);
        shared.total_frames.store(frames as u64, Ordering::Relaxed);
        let mut b = Bancada {
            mixer: std::mem::replace(&mut mixer, Mixer::new(48000, rtrb::RingBuffer::new(1).1, rtrb::RingBuffer::new(1).0)),
            cmd: cmd_tx,
            _ev: ev_rx,
            _p: p,
        };
        b.cmd
            .push(MixerCmd::Play(Box::new(DeckSource { shared, ring: c, gain: 1.0 })))
            .unwrap();
        // A tela do vinil abriu: daqui em diante o mixer guarda o que toca.
        b.cmd.push(MixerCmd::VinylMemory(Box::new(vec![0i16; memoria * 2]))).unwrap();
        b
    }

    fn toca(b: &mut Bancada, n: usize) -> Vec<f32> {
        let mut out = vec![0.0; n * 2];
        b.mixer.render(&mut out);
        out
    }

    fn gira(b: &mut Bancada, speed: f32) {
        b.cmd
            .push(MixerCmd::Vinyl(Some(VinylSpin { speed, max: f32::INFINITY })))
            .unwrap();
    }

    #[test]
    fn voltar_o_disco_toca_o_que_ja_tocou() {
        let mut b = bancada(40000, 20000);
        // Tocou normal um pedaço: é isso que dá para voltar.
        toca(&mut b, 4000);
        let guardado = b.mixer.vinyl.filled;
        assert!(guardado > 3000, "o mixer não guardou o que tocou: {guardado}");

        // Pegou o disco e girou para trás.
        gira(&mut b, -1.0);
        let out = toca(&mut b, 2000);
        assert!(b.mixer.vinyl.active, "o disco não ficou na mão");
        let ultimo = out[out.len() - 400..].iter().fold(0.0f32, |m, x| m.max(x.abs()));
        assert!(ultimo > 0.01, "voltar o disco não tocou nada (pico {ultimo})");
    }

    #[test]
    fn soltar_e_pegar_de_novo_continua_dando_som_para_tras() {
        let mut b = bancada(40000, 20000);
        toca(&mut b, 4000);
        gira(&mut b, -1.0);
        toca(&mut b, 1000);

        // Soltou: o app dá um seek, que no mixer é ReplaceCurrent na mesma
        // música, e depois solta o disco.
        let pos = b.mixer.current.as_ref().unwrap().src.shared.native_position();
        let (mut p2, c2) = rtrb::RingBuffer::<f32>::new(40000 * 2);
        for i in 0..20000u64 {
            p2.push(sample(pos + i)).unwrap();
            p2.push(-sample(pos + i)).unwrap();
        }
        let sh2 = DeckShared::new(2, 48000);
        sh2.start_frame.store(pos, Ordering::Relaxed);
        b.cmd
            .push(MixerCmd::ReplaceCurrent(Box::new(DeckSource { shared: sh2, ring: c2, gain: 1.0 })))
            .unwrap();
        b.cmd.push(MixerCmd::Vinyl(None)).unwrap();
        toca(&mut b, 1000);
        let guardado = b.mixer.vinyl.filled;
        assert!(guardado > 3000, "o seek de soltar jogou a memória fora: {guardado}");

        // Pegou de novo e voltou: tem que tocar.
        gira(&mut b, -1.0);
        let out = toca(&mut b, 2000);
        let ultimo = out[out.len() - 400..].iter().fold(0.0f32, |m, x| m.max(x.abs()));
        assert!(ultimo > 0.01, "no segundo gesto voltar não tocou (pico {ultimo})");
        std::mem::drop(p2);
    }

    /// O defeito do "de vez em quando não funciona": a saída de áudio reabre
    /// (fone, Bluetooth, volta da inatividade) e o `set_rate` trocava o
    /// `Vinyl` inteiro. O buffer voltava vazio, `grab` desistia calado e o
    /// disco girava sem som até a tela ser reaberta.
    #[test]
    fn a_saida_reabrir_nao_tira_o_disco_da_agulha() {
        let mut b = bancada(40000, 20000);
        toca(&mut b, 4000);
        assert_eq!(b.mixer.vinyl_frames(), 20000);

        // A saída reabriu noutra taxa (o motor chama isto em `open_output`).
        b.mixer.set_rate(44100);
        assert_eq!(b.mixer.vinyl_frames(), 20000, "a memória do disco sumiu com a troca de taxa");
        assert_eq!(b.mixer.vinyl.filled, 0, "o que foi gravado na taxa velha não pode tocar na nova");

        // Tocou mais um pouco, e a pessoa pega o disco: a agulha tem que descer.
        toca(&mut b, 4000);
        gira(&mut b, -1.0);
        let out = toca(&mut b, 2000);
        assert!(b.mixer.vinyl.active, "depois de reabrir a saída o disco não pegou");
        let ultimo = out[out.len() - 400..].iter().fold(0.0f32, |m, x| m.max(x.abs()));
        assert!(ultimo > 0.01, "depois de reabrir a saída voltar não tocou (pico {ultimo})");
    }

    #[test]
    fn a_rampa_segue_a_taxa_nova() {
        let mut b = bancada(4000, 2000);
        let antes = b.mixer.vinyl.step;
        b.mixer.set_rate(96000);
        assert!((b.mixer.vinyl.step - antes / 2.0).abs() < 1e-9, "a rampa não acompanhou a taxa");
    }

    /// Mixer vazio: os testes de transição põem os decks.
    fn mesa() -> Bancada {
        let (cmd, cmd_rx) = rtrb::RingBuffer::<MixerCmd>::new(32);
        let (ev_tx, ev) = rtrb::RingBuffer::<MixerEvent>::new(64);
        Bancada { mixer: Mixer::new(48000, cmd_rx, ev_tx), cmd, _ev: ev, _p: rtrb::RingBuffer::new(1).0 }
    }

    /// Deck todo decodificado com o sinal constante (l, r): o volume de
    /// cada deck aparece direto na saída.
    fn deck(token: u64, frames: usize, l: f32, r: f32) -> Box<DeckSource> {
        let (mut p, c) = rtrb::RingBuffer::<f32>::new(frames * 2);
        for _ in 0..frames {
            p.push(l).unwrap();
            p.push(r).unwrap();
        }
        let shared = DeckShared::new(token, 48000);
        shared.total_frames.store(frames as u64, Ordering::Relaxed);
        shared.eof.store(true, Ordering::Release);
        shared.ready.store(true, Ordering::Release);
        Box::new(DeckSource { shared, ring: c, gain: 1.0 })
    }

    #[test]
    fn interromper_a_transicao_nao_sobe_o_volume() {
        let mut b = mesa();
        // A só no canal esquerdo, B só no direito: cada canal mede um deck.
        b.cmd.push(MixerCmd::Play(deck(1, 19200, 0.5, 0.0))).unwrap();
        b.cmd
            .push(MixerCmd::SetNext(Some(deck(2, 48000, 0.0, 0.5)), Transition::Crossfade { frames: 4800 }))
            .unwrap();
        // O crossfade começa a 4800 frames do fim de A; para em 80% dele.
        let out = toca(&mut b, 19200 - 4800 + 3840);
        assert!(b.mixer.shared.transitioning.load(Ordering::Relaxed));
        let (a, bb) = (out[out.len() - 2], out[out.len() - 1]);
        b.cmd.push(MixerCmd::Play(deck(3, 4800, 0.0, 0.0))).unwrap();
        let out = toca(&mut b, 480);
        assert!(!b.mixer.shared.transitioning.load(Ordering::Relaxed), "a transição largada ficou marcada");
        let (pa, pb) = out.chunks(2).fold((0f32, 0f32), |(x, y), f| (x.max(f[0]), y.max(f[1])));
        assert!(pa <= a + 1e-4 && pb <= bb + 1e-4, "o volume subiu: A {a} → {pa}, B {bb} → {pb}");
    }

    #[test]
    fn faixa_curta_toca_um_terco_sozinha() {
        let mut b = mesa();
        let transicionando = |b: &Bancada| b.mixer.shared.transitioning.load(Ordering::Relaxed);
        b.cmd.push(MixerCmd::Play(deck(1, 9600, 0.5, 0.5))).unwrap();
        b.cmd
            .push(MixerCmd::SetNext(Some(deck(2, 4800, 0.5, 0.5)), Transition::Crossfade { frames: 2880 }))
            .unwrap();
        for _ in 0..1000 {
            if transicionando(&b) {
                break;
            }
            toca(&mut b, 48);
        }
        b.cmd
            .push(MixerCmd::SetNext(Some(deck(3, 48000, 0.5, 0.5)), Transition::Crossfade { frames: 2880 }))
            .unwrap();
        let mut sozinha = 0;
        for _ in 0..1000 {
            if b.mixer.shared.current.load(Ordering::Relaxed) == 3 {
                break;
            }
            toca(&mut b, 48);
            if !transicionando(&b) {
                sozinha += 48;
            }
        }
        assert_eq!(b.mixer.shared.current.load(Ordering::Relaxed), 3, "a seguinte não entrou");
        assert!(sozinha >= 4800 / 3 - 48, "a faixa curta tocou sozinha só {sozinha} de 4800 frames");
    }

    #[test]
    fn automix_atrasado_nao_mixa_e_a_proxima_entra() {
        let mut b = mesa();
        b.cmd.push(MixerCmd::Play(deck(1, 9600, 0.5, 0.5))).unwrap();
        let prox = deck(2, 48000, 0.25, 0.25);
        let sh = prox.shared.clone();
        sh.ready.store(false, Ordering::Release);
        let exec = AutomixExec {
            style: MixStyle::Blend,
            start_native: 4800,
            len: 2400,
            swap_at: 1200,
            beat: 480,
            echo_buf: vec![0.0; 4800 * 2],
            echo_pos: 0,
            mute_from: false,
        };
        b.cmd.push(MixerCmd::SetNext(Some(prox), Transition::Automix(Box::new(exec)))).unwrap();
        // B fica pronta bem depois do ponto planejado (4800).
        toca(&mut b, 6000);
        sh.ready.store(true, Ordering::Release);
        let mut out = Vec::new();
        for _ in 0..20 {
            out = toca(&mut b, 480);
            assert!(!b.mixer.shared.transitioning.load(Ordering::Relaxed), "mixou com as batidas fora do lugar");
        }
        assert_eq!(b.mixer.shared.current.load(Ordering::Relaxed), 2, "a próxima não entrou");
        assert!((out[out.len() - 1] - 0.25).abs() < 1e-4, "a próxima não está tocando: {}", out[out.len() - 1]);
    }
}
