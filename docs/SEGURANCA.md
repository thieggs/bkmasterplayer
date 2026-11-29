# Segurança e bugs: auditoria de 15/09/2026

Checkup completo do BKmasterplayer: o app (Flutter e motor em Rust), o BK
Analyzer (coordenador e trabalhador) e o Android. Tudo o que foi achado está
corrigido e coberto por teste; o que fica como risco aceito está no fim.

Para rodar de novo: `./dev/auditoria.sh` (tudo, uns 10 min) ou
`./dev/auditoria.sh --rapido`.

## Como foi feito

Os métodos seguem o que se usa em auditoria profissional de app móvel e de
Rust: OWASP MASVS/MASTG para o app, a cadeia RustSec para as dependências e
fuzzing para o que lê arquivo de fora.

| Método | Ferramenta | O que procura |
|---|---|---|
| Dependências com vulnerabilidade conhecida | cargo-audit (RustSec), osv-scanner (Google, Dart e Rust) | CVEs e avisos nas bibliotecas |
| Licenças | cargo-deny, política em `app/rust/deny.toml` | licença incompatível com o MIT |
| Segredos | gitleaks, no histórico inteiro do git | senha, chave, token commitados |
| Análise estática | clippy com regras de segurança (pânico, índice, conta, `unsafe`), `flutter analyze`, Semgrep (Rust, Kotlin, segredos) | padrões perigosos no código |
| Revisão manual | modelo de ameaças por superfície exposta à rede | falhas de lógica que ferramenta não vê |
| Teste de invasão | coordenador de teste (porta 4549) com o Navidrome de teste | autenticação, CSRF, path traversal, força bruta, corpo gigante |
| XSS no painel | Chrome sem janela (protocolo DevTools) e música com título malicioso | script injetado pelo título, artista, álbum ou nome de trabalhador |
| Fuzzing | `examples/fuzz_decode.rs`, no PC e no notebook | pânico ou travamento com arquivo de áudio corrompido |
| Fuzzing de propriedade | teste com milhares de análises aleatórias | pânico ou `NaN` no planejador do AutoMix |
| Acessibilidade | diretrizes do Flutter (`meetsGuideline`) | botão sem nome, área de toque < 48 dp, contraste |

## Superfícies de ataque

- **Rede local, sem login:** anúncios do Connect por UDP (47801), servidor do
  Connect/Festa (TCP 47800), Festa por Bluetooth (Nearby).
- **Coordenador do BK Analyzer** (porta 4540, rede de casa e Tailscale):
  painel com login do Navidrome, API dos players, API dos trabalhadores.
- **Dados que vêm de fora:** arquivos de áudio (servidor, aparelho, convidado
  da Festa), análises do servidor, temas importados.
- **Android:** componentes exportados (tela, serviço de mídia, botão de mídia,
  capas do Android Auto), backup.
- **BK Portal** (16/09/2026): porta 4530 só no localhost, mas exposta à
  internet inteira pelo túnel da Cloudflare e pelo Funnel do Tailscale. É a
  primeira superfície do projeto aberta para fora da rede de casa.

## Achados e correções

| Gravidade | Onde | O problema | Correção |
|---|---|---|---|
| **Crítica** | Festa | Um convidado aceito pedia a "capa" com um caminho (`/home/.../.ssh/id_rsa`) e recebia **qualquer arquivo de até 40 KB** do aparelho do dono: chave SSH, o `config.json` do BK Analyzer (token do Navidrome), preferências | Só sai capa de música que o dono mostrou (fila ou buscas), e só se os bytes forem de imagem. Música adicionada por convidado perde capa que aponte para arquivo |
| **Alta** | Connect | Para ver o que outro aparelho tocava, o app mandava **o token do Navidrome (u/t/s)** a qualquer aparelho que se anunciasse na rede, por HTTP. Um aparelho falso numa Wi-Fi pública colhia um login que vale para sempre | Desafio e resposta (HMAC-SHA256) com uma chave derivada da senha no login (PBKDF2, 100 mil rodadas), com prova dos dois lados. Pedido de status com hora e desafio novos (não dá para repetir). Conta antiga ativa com a senha uma vez, conferida pelo token guardado |
| Média | Festa | "Aceitar sempre" confiava no id que o convidado declara, o mesmo que o Connect anuncia na rede | Quem é aceito sempre recebe um passe secreto; o id sozinho não basta |
| Média | Festa | Upload sem oferta aceita, sem cota: um convidado enchia o disco | Upload só do arquivo oferecido e aceito, até o tamanho anunciado; 200 MB por música, 2 GB por Festa; arquivo sem oferta é apagado |
| Média | Coordenador | O login de player (u/t/s) não tinha limite de erro: dava para chutar senhas do Navidrome através dele | 20 erros por endereço em 5 min e ele para de perguntar ao Navidrome |
| Média | Coordenador | A gravação do timer e a da saída usavam o mesmo arquivo temporário: juntas, podiam corromper o `songs.json` (e a biblioteca voltaria a ser analisada do zero) | Uma gravação por vez |
| Média | Motor | A análise que vem do servidor ou do cache era usada sem conferência: valor absurdo (compasso de 0 tempos, `NaN`) podia derrubar o planejador | `TrackAnalysis::is_sane()` na entrada (servidor, cache, trabalhador); aceita as 5.448 análises reais da biblioteca e recusa as adulteradas |
| Média | Motor | Pânico ao decodificar calava o deck para sempre; na análise, parava as análises da sessão inteira | Pânico vira erro daquela música (o player pula; a análise segue); planejador protegido |
| Média | Dependências | `rustls` 0.23.44 com a RUSTSEC-2026-0285 (publicada em 14/09); `tokio`, `anyhow` com avisos de "unsound"; `futures-util` retirado | Atualizados |
| Média | Qualidade do streaming | O menu oferecia Opus, que o motor não decodifica: escolher Opus quebrava a reprodução | Só MP3; quem tinha Opus salvo foi migrado para MP3 no mesmo bitrate |
| Média | APK | O APK "só arm64" levava bibliotecas de plugins em x86_64 e armv7 (o plugin do Flutter põe as 3 ABIs em cada tipo de build e o Android junta com as nossas): um aparelho x86_64 (Chromebook, tablet Intel) escolhia x86_64, não achava o motor e fechava ao abrir | Filtro de ABI nos tipos de build; o APK tem só `arm64-v8a` |
| Média | Abertura | Qualquer falha ao iniciar o motor (visto: pânico da JNI dentro do cpal sob tradução ARM) deixava o app parado na tela de abertura, sem aviso; a captura de erros nova ainda escondia a mensagem do logcat | Chamadas ao cpal protegidas (pânico vira erro e a taxa cai no padrão); se o motor não iniciar, tela com o motivo e o relatório; erro não tratado volta a sair no logcat |
| Baixa | Coordenador | Uma thread por pedido, sem teto | 256 pedidos ao mesmo tempo; acima disso, 503 |
| Baixa | Android | O backup do Google levava as credenciais cifradas; restauradas noutro aparelho (sem a chave do Keystore), davam erro | Ficam fora do backup |
| Baixa | Tema importado | Nome de imagem aceitava `..` e arquivo oculto | Só nome simples, sem ponto no começo, até 80 caracteres |
| Baixa | Motor | `Instant::now() - 60 s` entra em pânico no Windows se o computador ligou há menos de um minuto | `checked_sub` |
| Baixa | Acessibilidade | Botões sem nome para o leitor de tela (favoritar, tocar/pausar e próxima no mini player, fechar); área de toque menor que 48 dp (tocar/pausar da barra, − e + dos downloads) | Nomes e áreas de toque corrigidos |
| Baixa | Layout | A barra do player do computador tinha altura fixa: no tablet (densidade padrão) os controles cortavam 12 px | Cresce com o conteúdo, no mínimo 84 dp |

Também: `clippy` zerado, blocos `unsafe` com a justificativa escrita, pasta
temporária do trabalhador fora do `/tmp`, e dois testes de render que
acusavam cortes falsos no build de debug passaram a um ritmo de 8× o tempo
real.

## O que foi verificado e está certo

- **Nenhum segredo no git** (todo o histórico; o único alerta é falso positivo, em `.gitleaksignore`). A chave de assinatura do Android está fora do git, com permissão 600.
- **Nenhuma vulnerabilidade** nas dependências Dart; licenças todas permissivas (a MPL-2.0 do symphonia vale só para os arquivos dele).
- **Credenciais:** o app nunca guarda a senha, só o token md5(senha + salt), no chaveiro do sistema (Keystore no Android, libsecret no Linux). TLS sempre conferido (nenhum desvio de certificado).
- **Coordenador:**
  - Senha nunca trafega nem é gravada; o token do Navidrome fica em `config.json` com permissão 600, numa pasta 700.
  - Sessões com 192 bits de `/dev/urandom`; cookie `HttpOnly` e `SameSite=Strict`; `POST` só com JSON, então formulário de outro site não passa.
  - Token dos trabalhadores comparado em tempo constante.
  - O `id` da música vira nome de arquivo higienizado: path traversal testado, dá 404.
  - Corpo limitado (1 MB, e 32 MB para o resultado da análise).
  - Na invasão de teste, deu 401 sem login ou com cookie inventado, 415 para formulário de outro site e 429 na 9ª senha errada.
- **Painel sem XSS:** título, artista, álbum e nome de trabalhador com `<script>`, `<img onerror>` e `<svg onload>` aparecem como texto; zero elementos injetados no DOM.
- **Decodificador robusto:** ~623 mil arquivos corrompidos (mp3, flac, ogg, opus, m4a) sem pânico nem travamento; o planejador passou em milhares de análises aleatórias sem pânico nem `NaN`.
- **Decodificadores novos (22/10/2026):** DSD (DSF/DFF), Monkey's Audio, WavPack, Opus (Ogg, WebM, MP4) e MP2 passaram por ~89 mil arquivos corrompidos em 4 min, sem pânico nem travamento. No build de depuração (que para em estouro aritmético), o fuzzing achou um estouro dentro do `ape-decoder`, com a tabela de seek corrompida. No release isso vira erro daquele arquivo: o próprio decodificador recusa quadro maior que 64 MB. As contas de posição do DSD passaram a saturar em vez de estourar.
- **ffmpeg do sistema** (só no computador, para arquivo do aparelho que nenhum decodificador embutido lê): chamado sem shell, com o caminho depois de `file:`. Um nome começando com `-` não vira opção, e `concat:` ou `http:` não viram protocolo. No Windows abre sem janela de console.
- **Android:** o provedor de capas exportado só aceita chave hexadecimal e abre só para leitura (sem path traversal); o Nearby grava arquivo com nome numérico; nada com `debuggable`.

## Checkup final (depois das correções e das funções novas)

`./dev/auditoria.sh` com fuzzing no PC e no notebook, todo verde:

- cargo-audit e osv-scanner: nenhuma vulnerabilidade (3 avisos de manutenção em dependências indiretas);
- cargo-deny: licenças dentro da política; gitleaks: nenhum segredo;
- clippy: zero avisos; `flutter analyze`: nenhum problema; Semgrep: só os 7 achados já revisados;
- 40 testes Rust e 98 Flutter passando (eram 57 no Flutter antes da auditoria);
- fuzzing: 439 mil arquivos de áudio corrompidos em 3 min, sem pânico nem travamento;
- as 5.448 análises reais da biblioteca aceitas pela validação;
- Android: sem `debuggable`, backup sem as credenciais.

Depois, o APK novo foi aberto no emulador (Android 15): timer, Connect
protegido (aviso, senha, ativação), buscas e diagnóstico conferidos na tela. Foi
aí que apareceram os dois últimos achados da tabela (ABIs do APK e a abertura
parada); o próprio registro de diagnóstico mostrou o erro na primeira tentativa.

## BK Portal: decisões de segurança (16/09/2026)

O portal publica um anúncio dizendo onde o servidor está agora. Sem cuidado
isso é um redirecionamento cego — quem escrevesse no anúncio mandaria o app, e
a senha de quem o usa, para o servidor que quisesse. O que foi feito:

- **Anúncio assinado (Ed25519).** A chave particular fica só na máquina de
  casa, em arquivo modo 600. O app confere a assinatura no Rust
  (`crate::portal`), nunca no Dart.
- **Chave fixada na primeira vez** (como o SSH). Anúncio bem assinado mas por
  outra chave é recusado, não seguido; o app nunca decide isso sozinho. A
  impressão digital aparece nos Ajustes e no `bk-portal link`, no mesmo
  formato, para conferir de viva voz.
- **Anúncio vence em 12 h.** Endereço sorteado pelo túnel grátis pode ser
  reciclado para outra pessoa; um anúncio velho deixa de servir de desvio.
- **Só `https`.** `http` só é aceito para endereço de casa (IP privado,
  `localhost`, `.local`, faixa da Tailscale). Senão um anúncio poderia rebaixar
  a conexão e a senha sairia em texto puro.
- **Superfície do analyzer cortada.** Pela internet só passam `/api/hello`,
  `/api/summary`, `/api/vectors` e `/api/analysis/`; `/api/summary` e
  `/api/vectors` exigem o login do player (u/t/s). O painel e a API dos trabalhadores — que
  baixa áudio com o login do dono — ficam para quem entra pela rede de casa.
- **Cabeçalhos de identidade apagados na entrada.** `Remote-User`,
  `Remote-Email`, `Remote-Name`, `X-Forwarded-User` e `X-Authenticated-User`
  são removidos: o Navidrome pode ser configurado para confiar neles, e vindos
  de fora só podem ser tentativa de entrar como outra pessoa.
- **Sem seguir redirecionamento** e sem compressão entre o portal e a máquina
  de casa (o cabeçalho repassado passaria a mentir).
- **Limites:** anúncio de no máximo 8 KB, endereço de 512, nome de 80.
- **Caminho com `..` é recusado na análise** (achado na revisão do próprio
  portal). A lista do que sai é por prefixo, e o proxy repassava o caminho
  como veio: `/api/analysis/../../api/worker/audio` passava pela lista e
  chegava inteiro ao coordenador. Não era explorável — o coordenador não
  normaliza e trata o resto como id de análise, que precisa estar no mapa de
  músicas conhecidas antes de tocar no disco —, mas a barreira dependia de um
  detalhe de quem está atrás dela. Agora trecho `.` ou `..`, inclusive
  escapado (`%2e%2e`, `..%2f`), ou contrabarra derrubam o pedido. Recusar em
  vez de normalizar, para não sobrar dúvida sobre o que o outro lado entende.
  Armadilha do teste: o `curl` normaliza o `..` antes de enviar; só com
  `--path-as-is` o vetor aparece.

**Checkup depois do portal** (`./dev/auditoria.sh`, 16/09/2026): nenhuma
vulnerabilidade em dependências (cargo-audit, osv-scanner), licenças dentro da
política, zero avisos do clippy e do flutter analyze, 49 testes Rust e 106
Flutter passando, 45.991 arquivos de áudio corrompidos no fuzzing sem pânico
nem travamento, e as 5.464 análises reais aceitas pela validação. O gitleaks
acusou a chave pública falsa do teste do portal — falso positivo, marcado.

## Atualização automática pelo GitHub (22/10/2026)

O app pergunta ao GitHub pelo último release ao abrir e, se for mais novo,
baixa e instala (`lib/data/app_update.dart`). Baixar e rodar executável é a
superfície mais sensível que existe, então:

- **Só HTTPS e só o repositório fixo** (`thieggs/bkmasterplayer`, no código):
  nada de endereço vindo de configuração ou de resposta de terceiro.
- **SHA-256 conferido** com o `digest` que o GitHub publica de cada arquivo do
  release. Sem o resumo publicado, não instala. Isso pega arquivo corrompido ou
  trocado no caminho; **não** protege contra quem controlar a conta do GitHub,
  porque o resumo vem do mesmo lugar.
- **Android confere a assinatura**: o sistema só instala por cima se o APK
  novo tiver a mesma chave do instalado. Essa é a barreira de verdade no
  celular, e é por isso que o release precisa sair assinado com a chave real
  (segredos `ANDROID_*` do workflow), nunca com a de depuração do runner.
- **Nada roda sem a pessoa:** Android confirma no instalador do sistema; o
  `.deb` pede a senha pelo `pkexec`; AppImage e Windows só trocam depois do
  "Atualizar"/"Instalar" (o download sozinho não instala).
- **FileProvider só da pasta `updates/`**, sem exportar, com permissão de
  leitura dada apenas ao instalador naquela chamada.

## Auditoria de 29/11/2026

Duas rodadas de leitura do código inteiro (Android nativo, scripts de `dev/`, CI, player, Connect/Festa, motor e servidores). Os consertos que mexem com segurança:

| Gravidade | Onde | O problema | Correção |
|---|---|---|---|
| Média | CI (release) | As Actions de terceiros (`subosito/flutter-action`, `softprops/action-gh-release`) iam por etiqueta `@v2`, que o dono pode apontar para outro código, no job que tem a chave de assinatura do APK | Presas pelo SHA do commit; token só de leitura no topo, escrita só no job que publica |
| Média | CI (release) | O release saía sem rodar nenhum teste, e a atualização automática o entrega a todos | Job `conferir` antes dos builds: `flutter analyze` e `flutter test`, e a seção do NOVIDADES.md |
| Média | Festa (Bluetooth) | O tamanho do quadro vinha do outro aparelho e a memória era reservada antes de ler (até 16 MB por conexão, antes de aceito) | O quadro grande cresce só com o que chega de fato |
| Média | Festa (Nearby) | Um convidado anunciava 65.535 pedaços de 30 KB e enchia a memória do dono; arquivos sem a mensagem deles ficavam no disco | Teto de 256 pedaços e de 4 arquivos esperando |
| Média | Recomendação offline | Arquivo de vetores com contagem falsa no cabeçalho pedia ~283 GB e derrubava o app a cada abertura | Contagens conferidas com o tamanho do arquivo antes de reservar |
| Baixa | Portal | `http://casa:80@fora.com` passava por endereço de casa: o `@` saía junto com a porta | `@` recusado antes de tirar a porta; casos no teste |
| Baixa | Festa | Pedidos de entrada sem teto: um script na rede enchia o dono de avisos | No máximo 10 pedidos esperando |
| Baixa | Modelo do analisador | Checksum vazio pulava a conferência do modelo baixado | Sem checksum que confira, não instala |
| Baixa | Portal | A chave particular nascia legível por todos e só depois virava 600 | Já criada com permissão 600 |

## Riscos que ficam (aceitos)

- **Bluetooth próprio da Festa sem criptografia** (BLE/L2CAP e RFCOMM no
  modo inseguro, sem pareamento obrigatório), como já era o Wi-Fi da Festa.
  Quem decide quem entra é o aceite do dono; arquivos têm teto de 210 MB no
  nativo, mais as cotas do Dart.
- **Conta do GitHub é a chave das atualizações** no PC: quem publicar um
  release em `thieggs/bkmasterplayer` faz o app de quem usa .deb, AppImage ou
  Windows instalar o que quiser (com o "Instalar" da pessoa). Proteção: 2FA na
  conta. No Android a assinatura do APK segura.

- **Rede local sem criptografia.** Connect e Festa falam HTTP e WebSocket
  puros. Com o desafio e resposta, quem escuta a rede não leva a senha nem o
  token, mas numa rede hostil alguém no meio do caminho ainda pode ver a fila e
  mandar comandos de reprodução durante uma sessão aberta. O mesmo vale para o
  Navidrome acessado por `http://` na rede de casa (limitação do próprio
  protocolo Subsonic, que leva o token na URL). Fora de casa, use a Tailscale
  (WireGuard) ou HTTPS.
- **Servidor de análise recebe o token do player.** O app manda o u/t/s para o
  coordenador conferir no Navidrome: configure só o seu próprio coordenador.
- **Passe da Festa em texto** na rede local e no Bluetooth: quem capturar a
  entrada de um convidado pode se passar por ele naquele dono (o estrago é pôr
  música na fila; os arquivos do aparelho não saem mais).
- **Força bruta offline:** quem capturar uma prova do Connect pode tentar
  adivinhar a senha fora do ar (o PBKDF2 deixa cada tentativa ~0,5 s). Senha
  forte resolve; é o mesmo risco do token md5 do Subsonic.
- **Avisos de manutenção** em dependências indiretas (`adler`, `derivative`,
  `instant`, via flutter_rust_bridge e souvlaki): não são vulnerabilidades;
  saem quando essas bibliotecas atualizarem.
- **Navidrome exposto à internet pelo portal.** Quem tiver o link chega na
  tela de entrada do Navidrome; o que segura é a senha dele. É a troca
  consciente por poder compartilhar com amigos. A tela web do Navidrome tem
  limite de tentativas próprio, mas a API `/rest` não tem (testado no 0.63.2:
  13 senhas erradas seguidas, nenhum freio). Por isso o portal conta as
  respostas "senha errada" (código 40 do `/rest`, em XML, JSON ou JSONP — o
  `f=jsonp` sai como `application/javascript` e escapava da contagem — e 401
  da análise) por
  cliente — `CF-Connecting-IP` pela Cloudflare, `X-Forwarded-For` pelo
  Funnel — e responde 429 depois de uns 10 erros; cada erro a mais tranca 30 s.
  Mesmo assim a senha tem de ser longa e aleatória.
- **Endereço do túnel é público por desenho.** O anúncio fica num endereço
  fixo e sem senha: quem souber o link do portal descobre o túnel de hoje. A
  proteção não é o segredo do endereço, é a senha do Navidrome.
- **Primeira conexão é confiança cega** (como o SSH na primeira vez): se
  alguém trocasse o anúncio *antes* de o app fixar a chave, passaria. Daí a
  impressão digital para conferir de viva voz.
- **Túnel grátis não tem garantia.** É produto de teste da Cloudflare, sem
  SLA; se cair, o Funnel continua servindo a música, devagar.
- **Painel do coordenador sem checagem de `Host`** (DNS rebinding): o cookie é
  preso ao endereço e `SameSite=Strict`, então um site de fora não usa a sua
  sessão; só a primeira configuração (antes de qualquer login) ficaria exposta.

## Fontes

- [OWASP MASVS](https://mas.owasp.org/MASVS/) e [MASTG: MobSF](https://mas.owasp.org/MASTG/tools/generic/MASTG-TOOL-0035/)
- [Checklist de segurança Flutter (Ostorlab)](https://docs.ostorlab.co/security/flutter_app_security_checklist.html)
- [Checklist de APK Android (HackTricks)](https://hacktricks.wiki/en/mobile-pentesting/android-checklist.html)
- [Rust: auditoria de dependências (Rust Project Primer)](https://rustprojectprimer.com/checks/audit.html) e [cargo-audit](https://crates.io/crates/cargo-audit)
- [Boas práticas de segurança em Rust 2026 (Corgea)](https://corgea.com/learn/rust-security-best-practices)
- [OSV-Scanner](https://github.com/google/osv-scanner) e [OSV-Scanner com Dart/Flutter](https://medium.com/@yshean/scan-your-dart-and-flutter-dependencies-for-vulnerabilities-with-osv-scanner-7f58b08c46f1)
- [Semgrep: Rust GA](https://semgrep.dev/products/product-updates/rust-ga-support-and-swift-beta-support/)
- [flutter_secure_storage: backup do Android](https://github.com/juliansteenbakker/flutter_secure_storage#disabling-auto-backup)
