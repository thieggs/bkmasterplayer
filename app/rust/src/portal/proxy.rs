//! O proxy do portal: Navidrome e BK Analyzer atrás de um endereço só.
//!
//! ```text
//!   /bk/portal.json   →  o anúncio assinado (não sai daqui)
//!   /bk/analise/...   →  BK Analyzer, e só o que o player precisa
//!   /...              →  Navidrome
//! ```
//!
//! O Navidrome fica na raiz de propósito: a interface web dele usa caminhos
//! absolutos (`/app`, `/rest`), então pendurá-lo num prefixo exigiria mexer
//! na configuração do Navidrome — que é do usuário e não se toca.

use std::collections::HashMap;
use std::io::Read;
use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};
use std::sync::Arc;
use std::time::{Duration, Instant};

use anyhow::{anyhow, Result};
use parking_lot::{Mutex, RwLock};
use tiny_http::{Header, Method, Request, Response, StatusCode};
use ureq::config::AutoHeaderValue;

use super::{Notice, ANALYSIS_PREFIX, NOTICE_PATH};

type Resp = Response<Box<dyn Read + Send>>;

/// Pedidos ao mesmo tempo. O streaming de uma música segura a thread pelo
/// tempo da faixa, então o teto é mais alto que o do coordenador.
const MAX_IN_FLIGHT: usize = 512;
/// Só isto do BK Analyzer sai para a internet. O painel, a API dos
/// trabalhadores (que baixa áudio com o login do dono) e o resto ficam de
/// fora: quem quiser mexer neles entra pela rede de casa.
const ANALYSIS_PUBLIC: [&str; 4] = ["/api/hello", "/api/summary", "/api/analysis/", "/api/vectors"];
/// Cabeçalhos que morrem em cada salto e não podem ser repassados.
const HOP_BY_HOP: [&str; 8] =
    ["connection", "keep-alive", "transfer-encoding", "te", "trailer", "upgrade", "proxy-authenticate", "proxy-authorization"];
/// Cabeçalhos de "quem é você" que um proxy reverso confiaria. Vindos da
/// internet são uma tentativa de entrar como outra pessoa: somem na entrada.
const IDENTITY_SPOOF: [&str; 5] = ["remote-user", "remote-email", "remote-name", "x-forwarded-user", "x-authenticated-user"];
/// Cada senha errada empurra o "pode tentar de novo" do cliente 30 s para
/// frente; passou de 5 min acumulados (uns 10 erros seguidos), ele leva 429.
/// Uma rajada paga a conta inteira: 500 tentativas juntas fecham ~4 h.
const FAILURE_COST: Duration = Duration::from_secs(30);
const FAILURE_SLACK: Duration = Duration::from_secs(300);

static STOP: AtomicBool = AtomicBool::new(false);
static IN_FLIGHT: AtomicUsize = AtomicUsize::new(0);

extern "C" fn on_signal(_: libc::c_int) {
    STOP.store(true, Ordering::SeqCst);
}

pub struct Config {
    pub listen: String,
    pub navidrome: String,
    pub analyzer: Option<String>,
}

/// O anúncio de agora, trocado pela thread que cuida do túnel.
#[derive(Default)]
pub struct Board(RwLock<Option<(Vec<u8>, String)>>);

impl Board {
    pub fn post(&self, n: &Notice) {
        *self.0.write() = serde_json::to_vec(n).ok().map(|b| (b, n.music.clone()));
    }

    fn read(&self) -> Option<Vec<u8>> {
        self.0.read().as_ref().map(|(b, _)| b.clone())
    }

    /// O endereço rápido que o anúncio aponta agora.
    fn music(&self) -> Option<String> {
        self.0.read().as_ref().map(|(_, m)| m.clone())
    }
}

struct App {
    cfg: Config,
    board: Arc<Board>,
    agent: ureq::Agent,
    failures: Failures,
}

/// Senhas erradas por cliente. A API Subsonic do Navidrome não tem limite
/// de tentativas (a tela web tem), e o portal a deixa aberta para a internet.
#[derive(Default)]
struct Failures(Mutex<HashMap<String, Instant>>);

impl Failures {
    fn blocked(&self, who: &str) -> bool {
        self.0.lock().get(who).is_some_and(|until| until.saturating_duration_since(Instant::now()) > FAILURE_SLACK)
    }

    fn add(&self, who: &str) {
        let now = Instant::now();
        let mut m = self.0.lock();
        if m.len() > 10_000 {
            m.retain(|_, until| *until > now);
        }
        let until = m.entry(who.to_string()).or_insert(now);
        *until = (*until).max(now) + FAILURE_COST;
    }
}

pub fn serve(cfg: Config, board: Arc<Board>) -> Result<()> {
    let listen = cfg.listen.clone();
    let http = tiny_http::Server::http(&listen).map_err(|e| anyhow!("não deu para abrir {listen}: {e}"))?;
    let agent: ureq::Agent = ureq::Agent::config_builder()
        .timeout_connect(Some(Duration::from_secs(10)))
        .timeout_recv_response(Some(Duration::from_secs(60)))
        // A resposta é repassada inteira: um 404 do Navidrome é um 404 aqui.
        .http_status_as_error(false)
        // Quem segue redirecionamento é o app; segui-los aqui esconderia
        // dele para onde foi mandado.
        .max_redirects(0)
        // Sem compressão entre o portal e a máquina de casa: o ureq
        // descompactaria a resposta e o cabeçalho repassado passaria a
        // mentir. Na saída quem compacta é a Cloudflare.
        .accept_encoding(AutoHeaderValue::None)
        .user_agent(concat!("BKmasterplayer-portal/", env!("CARGO_PKG_VERSION")))
        .build()
        .into();
    let app = Arc::new(App { cfg, board, agent, failures: Failures::default() });
    eprintln!("portal no ar em http://{listen}");
    // SAFETY: o tratador só grava num AtomicBool (seguro dentro de um sinal).
    unsafe {
        libc::signal(libc::SIGTERM, on_signal as extern "C" fn(libc::c_int) as libc::sighandler_t);
        libc::signal(libc::SIGINT, on_signal as extern "C" fn(libc::c_int) as libc::sighandler_t);
    }
    while !STOP.load(Ordering::SeqCst) {
        match http.recv_timeout(Duration::from_millis(500)) {
            Ok(Some(req)) => {
                if IN_FLIGHT.fetch_add(1, Ordering::SeqCst) >= MAX_IN_FLIGHT {
                    IN_FLIGHT.fetch_sub(1, Ordering::SeqCst);
                    let _ = req.respond(text(503, "ocupado; tente de novo"));
                    continue;
                }
                let app = app.clone();
                std::thread::spawn(move || {
                    app.handle(req);
                    IN_FLIGHT.fetch_sub(1, Ordering::SeqCst);
                });
            }
            Ok(None) => {}
            Err(e) => eprintln!("conexão: {e}"),
        }
    }
    eprintln!("portal saindo");
    Ok(())
}

pub fn stop() {
    STOP.store(true, Ordering::SeqCst);
}

pub fn stopping() -> bool {
    STOP.load(Ordering::SeqCst)
}

impl App {
    fn handle(&self, mut req: Request) {
        let raw = req.url().to_string();
        let path = raw.split('?').next().unwrap_or("/").to_string();
        if path == NOTICE_PATH {
            let r = match self.board.read() {
                Some(b) => Response::from_data(b).with_header(json_header()).with_header(no_store()).boxed(),
                // O portal subiu mas o túnel ainda não: o app tenta de novo.
                None => text(503, "o portal ainda não sabe o endereço de fora").boxed(),
            };
            let _ = req.respond(r);
            return;
        }
        let who = client_key(|n| header(&req, n));
        if self.failures.blocked(&who) {
            let wait = Header::from_bytes(&b"Retry-After"[..], &b"300"[..]).expect("cabeçalho fixo");
            let _ = req.respond(text(429, "senha errada vezes demais; espere uns minutos").with_header(wait));
            return;
        }
        let analysis = path.starts_with(ANALYSIS_PREFIX);
        let target = match path.strip_prefix(ANALYSIS_PREFIX) {
            Some(rest) => {
                let rest = if rest.is_empty() { "/" } else { rest };
                match (&self.cfg.analyzer, plain_path(rest) && ANALYSIS_PUBLIC.iter().any(|p| rest.starts_with(p))) {
                    (Some(base), true) => format!("{base}{}", with_query(&raw, rest)),
                    (Some(_), false) => {
                        let _ = req.respond(text(404, "essa parte da análise não sai de casa"));
                        return;
                    }
                    (None, _) => {
                        let _ = req.respond(text(404, "esse portal não serve análise"));
                        return;
                    }
                }
            }
            None => {
                if let Some(to) = self.board.music().and_then(|m| browser_detour(&req, &raw, &m)) {
                    let _ = req.respond(redirect(&to));
                    return;
                }
                format!("{}{}", self.cfg.navidrome, raw)
            }
        };
        let answer = self.forward(&mut req, &target, analysis);
        if let Ok((_, true)) = answer {
            self.failures.add(&who);
        }
        match answer.map(|(a, _)| a) {
            Ok(Answer::Whole(resp)) => {
                // A conexão cai no meio de uma música o tempo todo (pular
                // faixa, tela desligada): é rotina, não erro.
                let _ = req.respond(resp);
            }
            Ok(Answer::Live(live)) => {
                let _ = live.send(req.into_writer());
            }
            Err(e) => {
                eprintln!("{path}: {e:#}");
                let _ = req.respond(text(502, "o servidor de casa não respondeu"));
            }
        }
    }

    /// Repassa o pedido; o `bool` diz se a resposta foi "senha errada".
    fn forward(&self, req: &mut Request, target: &str, analysis: bool) -> Result<(Answer, bool)> {
        let method = req.method().clone();
        let mut out = ureq::http::Request::builder().method(method.as_str()).uri(target);
        for h in req.headers() {
            let name = h.field.as_str().as_str().to_ascii_lowercase();
            // O Host é o do portal; quem responde é a máquina de casa.
            if name == "host" || name == "accept-encoding" || HOP_BY_HOP.contains(&name.as_str()) || IDENTITY_SPOOF.contains(&name.as_str()) {
                continue;
            }
            out = out.header(h.field.as_str().as_str(), h.value.as_str());
        }
        let has_body = !matches!(method, Method::Get | Method::Head | Method::Delete) && req.body_length().unwrap_or(0) > 0;
        let resp = if has_body {
            // O corpo vai direto do soquete de entrada para o de saída.
            let mut reader = req.as_reader();
            self.agent.run(out.body(ureq::SendBody::from_reader(&mut reader))?)?
        } else {
            self.agent.run(out.body(ureq::SendBody::none())?)?
        };
        let status = resp.status().as_u16();
        let ctype = resp.headers().get("content-type").and_then(|v| v.to_str().ok()).unwrap_or("").trim_start().to_ascii_lowercase();
        let live = ctype.starts_with("text/event-stream");
        let mut headers = Vec::new();
        let mut length = None;
        for (name, value) in resp.headers() {
            let lower = name.as_str().to_ascii_lowercase();
            if HOP_BY_HOP.contains(&lower.as_str()) {
                continue;
            }
            // O tiny_http escreve o tamanho sozinho a partir do que recebe.
            if lower == "content-length" {
                length = value.to_str().ok().and_then(|v| v.parse::<usize>().ok());
                continue;
            }
            if let Ok(h) = Header::from_bytes(name.as_str().as_bytes(), value.as_bytes()) {
                headers.push(h);
            }
        }
        let mut reader: Box<dyn Read + Send> = Box::new(resp.into_body().into_reader());
        if live {
            return Ok((Answer::Live(Live { status, headers, reader }), false));
        }
        // O coordenador confere o login do player no Navidrome: um 401 dele
        // é uma senha testada. A API Subsonic responde senha errada com o
        // erro no começo do corpo, então só ele é espiado e depois devolvido.
        let wrong = if analysis {
            status == 401
        } else if subsonic_body(&ctype) {
            let mut head = Vec::with_capacity(512);
            Read::take(&mut reader, 512).read_to_end(&mut head)?;
            let wrong = wrong_password(&head);
            reader = Box::new(std::io::Cursor::new(head).chain(reader));
            wrong
        } else {
            false
        };
        Ok((Answer::Whole(Response::new(StatusCode(status), headers, reader, length, None)), wrong))
    }
}

enum Answer {
    Whole(Resp),
    Live(Live),
}

/// Resposta que chega aos pouquinhos e não pode esperar: os eventos do
/// Navidrome (`/api/events`), que a interface web usa para saber se o
/// servidor está vivo.
///
/// O tiny_http junta 8 KB antes de mandar um pedaço de resposta sem
/// tamanho; um evento tem poucos bytes, então nada saía, e a página
/// mostrava "Server Uptime: OFFLINE". Aqui o corpo vai direto ao soquete,
/// cada leitura empurrada na hora, e a conexão fecha no fim.
struct Live {
    status: u16,
    headers: Vec<Header>,
    reader: Box<dyn Read + Send>,
}

impl Live {
    fn send(mut self, mut out: Box<dyn std::io::Write + Send>) -> std::io::Result<()> {
        use std::io::Write as _;
        let mut head = format!("HTTP/1.1 {} {}\r\n", self.status, StatusCode(self.status).default_reason_phrase());
        for h in &self.headers {
            if h.field.equiv("connection") {
                continue;
            }
            head.push_str(&format!("{}: {}\r\n", h.field, h.value));
        }
        head.push_str("Connection: close\r\n\r\n");
        out.write_all(head.as_bytes())?;
        out.flush()?;
        let mut buf = [0u8; 8192];
        loop {
            let n = self.reader.read(&mut buf)?;
            if n == 0 || stopping() {
                return out.flush();
            }
            out.write_all(&buf[..n])?;
            out.flush()?;
        }
    }
}

/// Para onde mandar um navegador que chegou pelo Funnel.
///
/// O Funnel passa por Nova York (~8 Mbps); o túnel da Cloudflare fica
/// perto (~100 Mbps). O app já pula sozinho lendo o anúncio, mas o
/// navegador não sabe fazer isso — então quem abre uma página pelo link
/// fixo é mandado para o mesmo caminho no túnel. Só páginas (navegação de
/// verdade): o app e os clientes Subsonic não pedem HTML, e um pedido que
/// já veio pela Cloudflare não traz a marca do Funnel, então não há volta.
fn browser_detour(req: &Request, raw: &str, music: &str) -> Option<String> {
    detour(*req.method() == Method::Get, |n| header(req, n), raw, music)
}

fn header(req: &Request, name: &str) -> Option<String> {
    req.headers().iter().find(|h| h.field.as_str().as_str().eq_ignore_ascii_case(name)).map(|h| h.value.as_str().to_string())
}

/// Quem está do outro lado, para contar as senhas erradas.
///
/// Todo pedido chega pelo 127.0.0.1 (cloudflared e Tailscale rodam aqui),
/// então o endereço vem dos cabeçalhos, e só dos que o cliente não forja: a
/// Cloudflare sobrescreve o `CF-Connecting-IP`; o Tailscale põe a marca do
/// Funnel e o `X-Forwarded-For` (o último da lista é o que ele viu). Pedido
/// com as duas marcas é alguém forjando uma delas: cai num balde só.
fn client_key(header: impl Fn(&str) -> Option<String>) -> String {
    match (header("Tailscale-Funnel-Request").is_some(), header("CF-Connecting-IP")) {
        (false, Some(ip)) => ip.trim().to_string(),
        (true, None) => match header("X-Forwarded-For").as_deref().and_then(|v| v.rsplit(',').next()) {
            Some(ip) => format!("funnel {}", ip.trim()),
            None => "funnel".into(),
        },
        _ => "?".into(),
    }
}

/// Tipos em que a API Subsonic manda erro: XML, JSON e o JSONP (`f=jsonp`
/// sai como `application/javascript`; fora da lista, bastava pedir jsonp para
/// chutar senhas sem contar).
fn subsonic_body(ctype: &str) -> bool {
    ctype.contains("xml") || ctype.contains("json") || ctype.contains("javascript")
}

/// Resposta Subsonic de "usuário ou senha errados" (código 40), em XML ou JSON.
fn wrong_password(head: &[u8]) -> bool {
    let s = String::from_utf8_lossy(head);
    s.contains("failed") && (s.contains(r#"code="40""#) || s.contains(r#""code":40"#))
}

fn detour(get: bool, header: impl Fn(&str) -> Option<String>, raw: &str, music: &str) -> Option<String> {
    if !get {
        return None;
    }
    header("Tailscale-Funnel-Request")?;
    let page = match header("Sec-Fetch-Mode") {
        Some(mode) => mode == "navigate",
        None => header("Accept").is_some_and(|a| a.contains("text/html")),
    };
    let music = music.trim_end_matches('/');
    let same_place = header("Host").is_some_and(|h| music.strip_prefix("https://").or(music.strip_prefix("http://")) == Some(h.as_str()));
    (page && !same_place && music.starts_with("https://")).then(|| format!("{music}{raw}"))
}

fn redirect(to: &str) -> Resp {
    // 302 e sem cache: o nome do túnel muda a cada reinício do portal.
    let loc = Header::from_bytes(&b"Location"[..], to.as_bytes()).expect("endereço vem do anúncio");
    text(302, "a música mudou de endereço").with_header(loc).with_header(no_store()).boxed()
}

/// Caminho sem truque: nenhum trecho `.` ou `..`, nem contrabandeados em
/// `%2e%2e%2f`.
///
/// A lista do que pode sair da análise é por prefixo. Se um `..` chegasse
/// inteiro do outro lado e alguém o normalizasse,
/// `/api/analysis/../../api/worker/audio` viraria `/api/worker/audio` — e a
/// API dos trabalhadores, que baixa áudio com o login do dono, estaria na
/// internet. O coordenador de hoje não normaliza, mas a barreira não pode
/// depender disso.
fn plain_path(path: &str) -> bool {
    if path.contains('\\') {
        return false;
    }
    let decoded = unescape(path);
    !decoded.split('/').any(|seg| seg == "." || seg == "..")
}

/// Desfaz os `%XX` uma vez, para enxergar o caminho como o outro lado veria.
fn unescape(s: &str) -> String {
    let b = s.as_bytes();
    let mut out = String::with_capacity(s.len());
    let mut i = 0;
    while i < b.len() {
        if b[i] == b'%' && i + 2 < b.len() {
            if let Ok(v) = u8::from_str_radix(&s[i + 1..i + 3], 16) {
                out.push(v as char);
                i += 3;
                continue;
            }
        }
        out.push(b[i] as char);
        i += 1;
    }
    out
}

/// Junta o que veio depois do `?` ao caminho já sem o prefixo.
fn with_query(full: &str, path: &str) -> String {
    match full.split_once('?') {
        Some((_, q)) => format!("{path}?{q}"),
        None => path.to_string(),
    }
}

fn json_header() -> Header {
    Header::from_bytes(&b"Content-Type"[..], &b"application/json; charset=utf-8"[..]).expect("cabeçalho fixo")
}

fn no_store() -> Header {
    Header::from_bytes(&b"Cache-Control"[..], &b"no-store"[..]).expect("cabeçalho fixo")
}

fn text(code: u16, msg: &str) -> Response<std::io::Cursor<Vec<u8>>> {
    Response::from_string(msg).with_status_code(StatusCode(code))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_the_player_part_of_the_analyzer_is_public() {
        for (path, public) in [
            ("/api/hello", true),
            ("/api/summary", true),
            ("/api/analysis/abc123", true),
            ("/api/vectors", true),
            ("/api/worker/audio", false),
            ("/api/worker-setup", false),
            ("/api/state", false),
            ("/api/login", false),
            ("/", false),
        ] {
            assert_eq!(ANALYSIS_PUBLIC.iter().any(|p| path.starts_with(p)), public, "{path}");
        }
    }

    #[test]
    fn a_dot_dot_never_slips_past_the_list() {
        // Sem isto, quem normalizasse o caminho do outro lado chegaria na API
        // dos trabalhadores, que baixa áudio com o login do dono.
        for truque in [
            "/api/analysis/../../api/worker/audio",
            "/api/analysis/..%2f..%2fapi%2fworker%2faudio",
            "/api/analysis/%2e%2e/%2e%2e/api/worker/audio",
            "/api/analysis/x/../../api/worker-setup",
            "/api/hello/../worker/audio",
            "/api/analysis/./../api/state",
            "/api/analysis/..\\..\\api",
        ] {
            assert!(!plain_path(truque), "deixou passar: {truque}");
        }
    }

    #[test]
    fn ordinary_addresses_still_pass() {
        for ok in [
            "/api/hello",
            "/api/summary",
            "/api/analysis/KO2M9cOeJh2EO3NDPn13T7",
            // Id com caractere escapado é normal; só `.` e `..` incomodam.
            "/api/analysis/a%20b",
            "/api/analysis/musica.mp3",
        ] {
            assert!(plain_path(ok), "barrou à toa: {ok}");
        }
    }

    fn ask(get: bool, hs: &[(&str, &str)]) -> Option<String> {
        let header = |n: &str| hs.iter().find(|(k, _)| k.eq_ignore_ascii_case(n)).map(|(_, v)| v.to_string());
        detour(get, header, "/app/?x=1", "https://rapido.trycloudflare.com")
    }

    #[test]
    fn a_browser_on_the_funnel_goes_to_the_fast_tunnel() {
        let funnel = ("Tailscale-Funnel-Request", "?1");
        let host = ("Host", "pc.ts.net");
        assert_eq!(
            ask(true, &[funnel, host, ("Sec-Fetch-Mode", "navigate"), ("Accept", "text/html")]).as_deref(),
            Some("https://rapido.trycloudflare.com/app/?x=1")
        );
        // Navegador velho, sem Sec-Fetch.
        assert!(ask(true, &[funnel, host, ("Accept", "text/html,*/*")]).is_some());
        // Script da página, o app e clientes Subsonic ficam onde estão.
        assert!(ask(true, &[funnel, host, ("Sec-Fetch-Mode", "cors"), ("Accept", "text/html")]).is_none());
        assert!(ask(true, &[funnel, host, ("Accept", "application/json")]).is_none());
        assert!(ask(false, &[funnel, host, ("Sec-Fetch-Mode", "navigate")]).is_none());
        // Já veio pela Cloudflare (sem a marca do Funnel): não volta em círculo.
        assert!(ask(true, &[host, ("Sec-Fetch-Mode", "navigate")]).is_none());
        assert!(ask(true, &[funnel, ("Host", "rapido.trycloudflare.com"), ("Sec-Fetch-Mode", "navigate")]).is_none());
    }

    #[test]
    fn a_wrong_password_is_seen_in_xml_and_json() {
        let xml = br#"<?xml version="1.0" encoding="UTF-8"?><subsonic-response xmlns="http://subsonic.org/restapi" status="failed" version="1.16.1"><error code="40" message="Wrong username or password"></error></subsonic-response>"#;
        let json = br#"{"subsonic-response":{"status":"failed","version":"1.16.1","type":"navidrome","error":{"code":40,"message":"Wrong username or password"}}}"#;
        assert!(wrong_password(xml));
        assert!(wrong_password(json));
        // f=jsonp: o Navidrome 0.63 responde `application/javascript`.
        let jsonp = br#"cb({"subsonic-response":{"status":"failed","version":"1.16.1","type":"navidrome","error":{"code":40,"message":"Wrong username or password"}}})"#;
        assert!(subsonic_body("application/javascript") && wrong_password(jsonp));
        assert!(subsonic_body("application/xml") && subsonic_body("application/json; charset=utf-8"));
        assert!(!subsonic_body("audio/mpeg") && !subsonic_body("image/jpeg"));
        // Outro erro, resposta boa e um título com o texto escapado não contam.
        assert!(!wrong_password(br#"{"subsonic-response":{"status":"failed","error":{"code":70}}}"#));
        assert!(!wrong_password(br#"{"subsonic-response":{"status":"ok","song":{"title":"failed \"code\":40"}}}"#));
    }

    #[test]
    fn the_client_comes_only_from_headers_nobody_can_forge() {
        let key = |hs: &[(&str, &str)]| client_key(|n: &str| hs.iter().find(|(k, _)| k.eq_ignore_ascii_case(n)).map(|(_, v)| v.to_string()));
        assert_eq!(key(&[("CF-Connecting-IP", "203.0.113.7")]), "203.0.113.7");
        assert_eq!(key(&[("Tailscale-Funnel-Request", "?1"), ("X-Forwarded-For", "6.6.6.6, 198.51.100.2")]), "funnel 198.51.100.2");
        assert_eq!(key(&[("Tailscale-Funnel-Request", "?1")]), "funnel");
        // Pelo Funnel, inventar um CF-Connecting-IP novo a cada tentativa não
        // abre balde novo; pela Cloudflare, fingir ser do Funnel também não.
        assert_eq!(key(&[("Tailscale-Funnel-Request", "?1"), ("CF-Connecting-IP", "1.2.3.4")]), "?");
        assert_eq!(key(&[]), "?");
    }

    #[test]
    fn ten_wrong_passwords_close_the_door_and_a_burst_pays_for_all() {
        let f = Failures::default();
        for _ in 0..10 {
            assert!(!f.blocked("a"));
            f.add("a");
        }
        assert!(!f.blocked("a"), "10 erros ainda passam");
        f.add("a");
        assert!(f.blocked("a"));
        assert!(!f.blocked("b"), "um cliente não tranca o outro");
        for _ in 0..500 {
            f.add("c");
        }
        let until = *f.0.lock().get("c").unwrap();
        assert!(until.saturating_duration_since(Instant::now()) > Duration::from_secs(4 * 3600));
    }

    #[test]
    fn the_query_survives_the_prefix_being_cut() {
        assert_eq!(with_query("/bk/analise/api/summary?u=x&t=y", "/api/summary"), "/api/summary?u=x&t=y");
        assert_eq!(with_query("/bk/analise/api/hello", "/api/hello"), "/api/hello");
    }
}
