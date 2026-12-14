# Novidades

O que mudou em cada versão. O release no GitHub traz esta seção no topo,
tirada daqui pelo `.github/workflows/release.yml`.

## v1.8.11

### Tela com knob: o toca-discos gira o disco do player

- O knob agora é a mão no disco de vinil do app, com os mesmos ajustes
  (Configurações > Personalização gráfica): o som acompanha o giro, com o tom
  subindo e descendo, e toca de trás para frente girando ao contrário. Uma
  volta do knob é uma volta do disco.
- Parou de girar, o disco é solto: desliza até a velocidade normal e a música
  segue de onde ele parou. O tempo na tela acompanha a agulha.
- Precisa do firmware novo da tela.

## v1.8.10

### Tela com knob: animação na música sem letra

- **Sem letra** (novo ajuste da tela, em Configurações > Tela com knob): no
  lugar do aviso de música sem letra (ou com letra sem sincronia), a tela
  mostra barras de som ou um golfinho pulando nas ondas. O editor da tela no
  app mostra também.
- **As barras seguem o som de verdade:** o app mede o que está tocando nele e
  manda para a tela enquanto ela mostra as barras. Com a música tocando em
  outro aparelho, as barras só acompanham a música.
- Precisa do firmware novo da tela. Na tela pela USB, atualize a ponte
  (`bash pc/instalar.sh`, do projeto da tela).

## v1.8.9

### Tela com knob: menu rápido e toca-discos

- **Menu rápido:** nova ação para os cliques da tela (escolha em Configurações >
  Tela com knob, ex.: 2 cliques). Por cima da letra aparecem anterior, pausar,
  próxima e o + e o − do aleatório smart, com o nome embaixo; gire e clique. A
  marca que a música já tem aparece na tela.
- **Toca-discos** (no menu de segurar o botão, de brincadeira): girar o knob
  adianta ou volta a música; um giro rápido pula mais. Pela tela do carro
  também, a partir desta versão.
- Precisa do firmware novo da tela.

### Pequenas melhoras

- Tela com knob: o endereço do editor no navegador aparece, com botão de
  copiar (o app no celular, o editor no computador).
- Editor da tela no app: tocar ou arrastar pega o elemento onde o dedo
  encostou, até no vão entre os traços de um número.

## v1.8.8

### Tela com knob em aba própria

- **Tudo da tela com knob num lugar só:** Configurações > Tela com knob. Lá
  ficam a tela do carro (Android), os arquivos de personalização e as opções
  que a tela manda. Antes ficavam dentro de Aparelhos e Festa e só apareciam
  depois que a tela ligava; agora a aba aparece sempre, para dar para montar
  arquivos antes de ter a tela.

## v1.8.7

### Arquivos de personalização da tela

- **Relógio e tela de música do seu jeito na tela com knob.** Em
  Configurações > Aparelhos e Festa > Personalizar a tela, a nova seção
  Arquivos de personalização guarda arquivos `.bktela.json`, que redesenham o
  relógio e a tela de música com textos (hora, data, música, tempo, volume,
  baterias), a letra, barras, ponteiros, formas e até 4 imagens, e podem trazer
  ajustes prontos. Toque num para usar: ele chega na tela na hora. Padrão volta
  ao desenho de fábrica.
- **Três jeitos de fazer um:** Criar no app (editor com prévia igual à tela,
  arrastar para mover e foto que vira imagem da tela), o
  [editor no navegador](https://thieggs.github.io/tela-ender3-bkmasterplayer/editor/),
  com mais espaço no computador, ou adicionar o arquivo de outra pessoa (por
  arquivo ou colando o texto). Vem com exemplos e um "Como fazer o seu".
  Precisa do firmware novo da tela e, no PC pela USB, da ponte nova.

## v1.8.6

### Personalizar a tela

- **A tela com knob (do PC ou do carro) agora se personaliza pelo app.** Em
  Configurações > Aparelhos > Personalizar a tela: o que cada clique faz
  (pausar, próxima, anterior, mudo, relógio ou nada), o sentido do knob e o
  passo do volume, tema do relógio (Digital, Moderno, Analógico ou Segundos)
  e quando ele aparece, disquinho girando, tamanho da letra, tempo restante,
  velocidade do texto, cores invertidas e tela girada. Mudou, a tela muda na
  hora. As escolhas ficam guardadas no app, e o menu do botão da tela (segure
  2 s) troca as mesmas. As opções vêm da própria tela: a página aparece
  depois que ela liga uma vez.

### Consertos

- **Tela do carro:** acentos vindos da tela não se perdem mais quando a
  mensagem chega em pedaços pelo Bluetooth.

## v1.8.5

### Tela do carro

- **A tela da Ender 3 agora vai para o carro.** Num ESP32 com bateria, ela
  liga no celular Android por Bluetooth e mostra música, letra, progresso e a
  bateria dela e a do celular. O knob controla volume, pausa, próxima e
  anterior. Escolha a tela em Configurações > Aparelhos > Tela do carro: daí
  em diante o app conecta sozinho sempre que ela liga. Como montar está em
  [tela-ender3-bkmasterplayer](https://github.com/thieggs/tela-ender3-bkmasterplayer).
- **As telas viram relógio.** Depois de 10 segundos sem música, a tela (do PC
  ou do carro) mostra a hora e a data. O app agora manda a hora para ela.

### Consertos

- **Tocar sem internet não gera mais um erro a cada música.** Sem resposta do
  servidor, o registro do que você ouviu falhava com um erro solto. Agora
  falha em silêncio, como devia.

## v1.8.4

### Aleatório smart igual em todo aparelho

- **As marcas "+" (mais disso) e "−" (nunca) agora valem em todos os seus
  aparelhos.** Marcou no celular, o computador já sabe. Elas ficam guardadas
  no servidor, numa playlist privada que não aparece na sua lista. Marcou sem
  internet, o app guarda e manda quando voltar.

### Continue de onde parou em outro aparelho

- **Abriu o app em outro aparelho, a fila vem junto.** Se você estava ouvindo
  outra música no outro aparelho, o app abre nela, com a mesma fila.

### Telinhas no Connect

- **O Connect aceita telas pequenas, como a tela da Ender 3 com um ESP8266.**
  Ela mostra música, artista, letra sincronizada e progresso, e o knob
  controla volume, pausa, próxima e anterior. O projeto, com o passo a passo
  para montar, está em
  [tela-ender3-bkmasterplayer](https://github.com/thieggs/tela-ender3-bkmasterplayer).

## v1.8.3

### Consertos de uma auditoria do código inteiro

O código todo foi revisado em três rodadas, procurando travamentos, perda de
dados e falhas de segurança. O que dá para notar:

- **"Tocar tudo" e "Aleatório" na aba Músicas não travam mais o app.** Com
  uma página ainda carregando, o app congelava e só voltava fechando à força.
- **No Android, o app não some mais pausado depois de um toque no fone.** Com
  "Manter o app vivo quando pausado" ligado, um botão do fone ou do carro com
  a música parada deixava o Android fechar o app. E, pausado, o celular agora
  volta a dormir, em vez de gastar bateria.
- **Pular para a frente numa música que ainda está baixando é na hora.** Antes
  esperava o download chegar naquele ponto.
- **Mudar de música no meio de uma mixagem não dá mais estalo.** Música muito
  curta (vinheta, intro) toca pelo menos um terço sozinha no crossfade. E
  quando a próxima demora a carregar e o AutoMix ia começar atrasado, com as
  batidas fora do lugar, entra um corte no fim da faixa.
- **Uma queda curta do túnel não corta mais a música:** o app tenta de novo.
  E uma queda de rede não faz mais a rádio achar que a música não tem
  parecidas.
- **Aleatório:** desligar não traz de volta as músicas que você limpou da
  fila, e "Tocar a seguir" fica logo depois da atual.
- **Volume:** o timer para dormir não deixa mais o volume preso baixo, e a
  mudança feita logo antes de fechar o app é guardada.
- **Playlist:** dois toques rápidos em "remover" não tiram mais a música
  errada.
- **Aleatórios salvos** não somem mais por diferença de maiúsculas no nome de
  usuário, nem quando a playlist fica vazia.
- **Atualização:** o download não fica mais preso em "baixando" quando a
  conexão trava.
- **Se o motor de áudio não carregar,** aparece a tela de erro com o motivo,
  em vez de uma janela branca. E a abertura não espera mais a conferência dos
  modelos de análise.
- **Arquivos de 5 canais (5.0)** não perdem os canais de trás ao virar
  estéreo, e o 5.1 não distorce mais nos trechos altos.
- **Letras e capas:** sem internet, a música não fica mais marcada como "sem
  letra".
- **O link de compartilhar** sai sempre com o endereço principal da conta, o
  que abre fora de casa.
- **Temas e listas guardados** com o arquivo estragado são postos de lado
  (`.bad`) em vez de apagados.

### Festa e Connect

- **Festa por Bluetooth mais firme:** não para a cada pedaço do arquivo e não
  reserva memória à toa com um pacote estragado.
- **Voltar para a tela inicial durante a Festa** não deixa mais a Festa muda,
  e os avisos de "Festa por perto" voltam depois de o app fechar sozinho.
- **Músicas ".MP3"** (extensão em maiúscula) mandadas por convidados tocam.
- **No máximo 10 pedidos de entrada esperando** na Festa, e quem desiste
  antes de ser aceito não fica como convidado fantasma.
- **Uma resposta estranha de outro aparelho** não derruba mais o Connect.

### BK Portal e servidor

- **O BK Portal bloqueia por uns minutos quem erra a senha muitas vezes,** e
  recusa endereços com um "@" escondido.
- **O modelo completo do AutoMix** só é instalado se o arquivo baixado
  conferir.
- **Os scripts de faxina da biblioteca** não sobrescrevem mais o original
  guardado, param no primeiro erro e sempre guardam como desfazer.

Atualize todos os aparelhos: os consertos da Festa e do Connect valem dos dois
lados.

## v1.8.2

### Connect: devolver a música para o aparelho de antes travava tudo

Tocando no celular, mandar para o PC funcionava. Mas, do PC, mandar de volta
para o celular deixava os dois presos: cada um controlava o outro, e nenhum
tocava. Agora a música volta para o celular na mesma faixa e no mesmo ponto,
e o PC passa a ser o controle.

- **Um aparelho que só está controlando outro não aparece mais como
  "tocando"** na lista de aparelhos. Antes, escolher ele só passava a
  controlá-lo, em vez de mandar a música para lá.
- **Trocar de aparelho pausa o de antes.** Controlando o PC pelo celular e
  escolhendo um terceiro aparelho, a música ia para ele, mas o PC continuava
  tocando junto.
- **Receber a música de outro aparelho tira este da Festa**, se ele estava
  ouvindo uma.

Atualize todos os aparelhos: o conserto fica em quem recebe a música.

## v1.8.1

### iPhone: o guia de instalação de hoje

Instalar no iPhone mudou bastante em outubro de 2026, e o guia
([docs/IPHONE.md](https://github.com/thieggs/bkmasterplayer/blob/main/docs/IPHONE.md))
foi refeito:

- **O caminho agora é o iloader**, um programa gratuito que roda no Linux, no
  Windows e no Mac. Ele instala o app direto pelo cabo, ou instala o SideStore,
  que depois renova e atualiza o app no próprio celular. É o que o próprio
  SideStore recomenda hoje.
- **Modo de Desenvolvedor:** o iPhone exige, e o guia antigo não falava.
- **Erro -80045 ou -80046 ao entrar no SideStore:** a Apple mudou o login em
  outubro. O guia traz o contorno que está funcionando.
- **Uma tabela com os erros mais comuns** e o que fazer em cada um.
- **A Festa não depende da permissão paga da Apple** (o guia dizia que sim):
  ela acha os outros por Bonjour, que o iPhone libera. No Connect, a lista
  automática fica vazia lá, mas dá para adicionar o aparelho pelo endereço.
- **O link "como instalar" das páginas de release dava erro 404.** Agora abre
  o guia.

### iPhone: servidor em http:// com nome de domínio

No iPhone, o app só conectava por http:// em endereço IP (como
`http://192.168.1.10:4533`). Um servidor em `http://meuservidor.com` era
barrado pelo iOS. Agora funciona como no Android.

### Por baixo

- **O .ipa é conferido antes de publicar.** O build barra o que já faz a
  instalação por fora falhar, como uma extensão que gasta as vagas da conta
  grátis.
- **Cada versão também é aberta num iPhone simulado**, para pegar app que
  fecha sozinho logo ao abrir. A v1.8.1 abriu no iOS 26.5.
- **O iPhone é compilado sempre com o mesmo macOS e o mesmo Xcode**, como o
  Linux desde a v1.7.1.

## v1.8.0

### Aleatórios smart salvos em todos os seus aparelhos

O que você salva na aba **Aleatórios smart** agora aparece em todo aparelho
logado na mesma conta: celular, PC, notebook. Renomear, apagar e o "usado por
último" também acompanham.

- **Fica no seu servidor.** Cada salvo vira uma playlist privada no Navidrome,
  chamada "Aleatório smart: <nome>". As músicas dela são as que mais puxam o
  estilo. Essas playlists não aparecem na aba Playlists do app.
- **Atualiza sozinho** ao abrir o app e ao abrir a aba. Para forçar, puxe a
  lista para baixo.
- **Sem internet também funciona.** O que você salvar ou apagar fica
  guardado no aparelho e vai para o servidor quando a conexão voltar.
- **Os salvos que você já tinha** sobem na primeira vez que o app abrir com
  esta versão.

Com as músicas do próprio aparelho (sem servidor), os salvos continuam só
nele.

## v1.7.1

### Linux: o app voltou a abrir

O .deb e o AppImage da v1.7.0 não abriam na maioria dos Linux. Davam
"GLIBC_2.43 not found" ou "CPU ISA level is lower than required", ou não
aparecia nada ao clicar no ícone. O GitHub tinha trocado sozinho o Ubuntu que
compila o app por um bem mais novo, e o app saiu exigindo:

- **glibc 2.43**, que o Debian 13, o Ubuntu 24.04 e o Mint 22 não têm;
- **processador com AVX2**, que Intel de antes de 2013 e vários Celeron e
  Pentium não têm.

Agora o app é compilado sempre na mesma versão do Ubuntu (24.04). Antes de
empacotar, o build confere se ele abre num PC antigo. O resto do app é igual
à v1.7.0. Windows, Android e iPhone não mudam.

## v1.7.0

### Aleatório smart: botões "+" e "−"

Com o aleatório smart ligado, aparecem dois botões nos controles do player:
**−** ao lado do aleatório e **+** ao lado do repetir. Os dois valem para a
música que está tocando.

- **−: nunca mais esse tipo de música.** A música pula na hora e a região de
  estilo em volta dela sai do modo, sem esquecer com o tempo. O pulo comum só
  tira a música e as quase iguais a ela, e esquece depois de umas 30 músicas.
- **+: mais disso, sempre.** A música passa a puxar as mais parecidas com ela
  em toda sessão, com mais força que favoritar. As duas próximas da fila já
  vêm parecidas com ela.
- **As marcas se somam.** Marcar um rock e um samba traz os dois, não uma
  mistura. E elas convivem com o que o modo aprende sozinho.
- **Valem para sempre**, até você tirar. Apertar de novo desmarca. Para ver ou
  tirar marcas, abra o painel **O que ele aprendeu** (seções **Sempre (+)** e
  **Nunca (−)**, com ✕). Com o modo desligado, o painel abre em **Ajustes →
  Recomendações → Suas marcas**.
- No Android, os dois botões aparecem também na **notificação** e no **Android
  Auto**.
- Sem a análise guardada no aparelho, o "−" tira a música e o mesmo artista.

### Aleatórios smart salvos

- **Salve o estilo de um aleatório smart** e volte a ele quando quiser. Com o
  modo tocando, toque em **Salvar este estilo** no painel **O que ele aprendeu**
  (🧠) e dê um nome. O app sugere os artistas que mais estão puxando. Fica
  guardado o que ele aprendeu até ali: o que está puxando, com a força de cada
  um, e o que está evitando.
- **Aba nova: Aleatórios smart.** Fica na barra lateral do computador e na
  **Biblioteca** do celular. Tocar um salvo recomeça o modo daquele ponto, e
  ele continua aprendendo. Pelos três pontinhos dá para renomear e excluir,
  com desfazer.
- Se o aleatório veio de um salvo, o botão de salvar oferece **atualizar
  aquele** ou salvar como novo.
- No **Android Auto**, os salvos aparecem no Início, em **Aleatórios smart**.
- As marcas "+" e "−" não entram no salvo: elas já valem em todo aleatório
  smart.

### Player em celular estreito

- Em telas com menos de 400 dp de largura, a fileira de botões de baixo
  (favoritar, rádio, timer…) passava da tela. Agora ela quebra a linha.
## v1.6.1

Versão de correções. No fim está a lista de tudo o que já foi corrigido nas
versões anteriores.

### Baixar a biblioteca inteira

- **"Baixar todas as músicas" mostra a qualidade antes de começar.** A janela de
  confirmação traz a **Qualidade dos downloads** e dá para trocar ali mesmo. O
  que você escolher fica salvo nos ajustes.
- **O tamanho mostrado estava errado.** A janela e a barra de progresso somavam
  sempre o tamanho dos arquivos originais, mesmo baixando em MP3. Agora as duas
  usam a qualidade escolhida. Uma biblioteca de 229 GB, quase toda em FLAC, cai
  para uns 65 GB em MP3 320 e uns 27 GB em MP3 128.
- **Instalação nova baixa em MP3 320.** Antes o padrão era o arquivo original.
  Quem já usa o app continua com a qualidade salva: se for Original, a janela
  mostra isso e o tamanho antes de baixar.
- **"Baixar as novas" conta só o que falta.** Antes a janela falava da
  biblioteca inteira, mesmo faltando poucas músicas. Com tudo baixado, ela avisa
  e não baixa nada.
- **Trocar a qualidade com a biblioteca já baixada agora avisa antes** que a
  cópia atual sai do aparelho e que tudo baixa de novo.
- A janela escrevia "1 músicas". Agora escreve "1 música".

### Aleatório smart

- **O aviso "Menos disso" não fica mais preso na tela.** Por causa do botão
  **Desfazer**, ele só saía se alguém fechasse. Agora some sozinho em 10
  segundos. E pular várias seguidas mostra só o último aviso, em vez de deixar
  um por música esperando a vez.

### iPhone

- **"Abrir no SideStore" com o LiveContainer.** O SideStore que vem dentro do
  LiveContainer não atende o link que o botão usava, e você caía na página do
  release. Agora o botão tenta o SideStore, depois a aba Fontes do LiveContainer
  e só então a página.
- **Dois erros de instalação no LiveContainer+SideStore explicados no
  [guia do iPhone](https://github.com/thieggs/bkmasterplayer/blob/main/docs/IPHONE.md).**
  Nenhum dos dois é defeito do `.ipa`:
  - "Falha ao encontrar certificado… JIT-Less": falta importar uma vez o
    certificado do SideStore embutido.
  - "A sua assinatura do código é inválida": o certificado foi revogado por
    outro programa que assina com o mesmo Apple ID.

### Corrigido nas versões anteriores

**v1.5.0**

- No computador, entrar pela lista de Festas por perto falhava com "o pedido não
  foi aceito".
- "Seu endereço" mostrava a porta errada com outra cópia do app aberta no mesmo
  computador.

**v1.4.1**

- Música trocada no servidor por outro arquivo parava de tocar, com "formato não
  reconhecido".
- A resposta de erro do servidor ficava guardada no cache como se fosse a música.
- Os sete métodos da rádio davam as mesmas músicas quando a música de partida
  ainda não tinha análise.
- `.ape` grande vindo do servidor falhava no começo com "short read".

**v1.4.0**

- Música em Opus dava "formato não suportado".
- `.m4a` com HE-AAC dava erro ao abrir, em vez de tocar pela conversão.
- Pular para um ponto da música não caía no lugar exato: o Vorbis caía 23 ms
  adiantado, o Opus em WebM 5 ms, e o MP3 e o AAC davam um estalinho depois do
  pulo.

**v1.3.0**

- A Festa por Bluetooth não achava ninguém em celular novo, e música mandada por
  Bluetooth travava.
- Depois de uma recusa ou de a conexão cair, o convidado não voltava a procurar
  sozinho, e o mesmo dono aparecia duas vezes na lista.
- A rádio ia pulando de parecida em parecida até virar outro estilo.
- Com a recomendação no aparelho ligada, os vetores não carregavam ao abrir o
  app, e todos os métodos da rádio davam as mesmas músicas.
- O eco do AutoMix cortava até uns 8 segundos do final da música.
- Música pausada acordava o processador o tempo todo, o que ajudava o Android a
  fechar o app em segundo plano.
- Regravar a fila inteira a cada 15 segundos dava um engasgo de tempos em tempos.
- O app travava (ANR) quando a capa demorava a baixar com a notificação aberta.
- Sobrava um erro solto no registro de diagnóstico quando a consulta do tipo de
  rede falhava.
- A capa aparecia cinza no carro, e com ela sumia a cor da tela.
- O app nem aparecia na lista de fontes de música em carro com Android de fábrica
  (Automotive OS).

**v1.2.0**

- Voltar o disco de vinil não tocava nada.
- Voltar o disco só alcançava uns 2 segundos.
- O deslize do disco levava sempre o mesmo tempo, fosse o arremesso forte ou de
  leve.

**v1.1.0**

- Tema escrito à mão com texto onde devia ter número derrubava o app.
- No iPhone, o motor de áudio não ligava.

## v1.6.0

### Aleatório smart

- **Um aleatório que aprende com você.** Ele puxa poucas músicas por vez
  (4, ou de 2 a 10 nos ajustes). A primeira rodada é sorteio, ou começa em
  volta de uma música que você escolher.
  - **Ouviu inteira:** ele entende que você gostou e puxa mais daquele estilo.
  - **Pulou logo no começo** (antes de 30 segundos): entende que não gostou.
    A música não volta, e as muito parecidas com ela também não. Dois pulos
    no mesmo estilo afastam o estilo inteiro.
  - **Pulou no meio:** não conta nem a favor nem contra.
  - **Voltar para ouvir de novo e favoritar** contam ainda mais a favor.
- **Não fecha num estilo só.** De tempos em tempos entra uma música de um
  canto da biblioteca que você ainda não ouviu. Se você pular várias seguidas,
  ele vai procurar em outros estilos. E o que você fez vai perdendo peso aos
  poucos, então o modo acompanha quando o seu humor muda.
- **Você vê o que ele entendeu.** Depois de um pulo rápido aparece
  "👎 Menos disso", com **Desfazer**. O ícone no player abre
  **"O que ele aprendeu"**: as músicas que estão puxando e as que estão sendo
  evitadas, cada uma com um ✕ para esquecer.
- **Onde ligar:** na Início, no menu de qualquer música ("Aleatório smart a
  partir desta"), na rádio do player, no botão da fila e no Android Auto.
  Ajustes em Configurações → Recomendações.
- Funciona offline e fica tudo no aparelho, com a análise do AudioMuse
  guardada. Sem ela, o servidor responde, e o modo só tira a própria música
  pulada.

### iPhone: atualização pelo SideStore

- **Versão nova chega no próprio iPhone, sem computador.** Cada release
  publica uma fonte do SideStore (`sidestore.json`). Com ela adicionada, o
  SideStore mostra a atualização em **My Apps** e instala ali mesmo. O passo a
  passo está em [IPHONE.md](IPHONE.md).
- O aviso de versão nova no iPhone ganhou o botão **Abrir no SideStore**, que
  adiciona a fonte com um toque.

## v1.5.0

### Festa no player de sempre

- **Quem entra numa Festa continua no player normal.** A tela da Festa agora
  serve só para conectar. Ao entrar, a barra, a tela cheia, a fila e a
  notificação passam a mostrar e controlar o que toca no aparelho de quem abriu
  a Festa. Tocar, pausar, passar, voltar e arrastar a barra valem para todos.
- **Mandar música é como tocar.** O "Tocar", o "Tocar a seguir" e o
  "Adicionar à fila" de qualquer página (álbum, playlist, busca, Android Auto)
  mandam para a Festa:
  - "Tocar" e "a seguir" entram como próximas, sem cortar a música de ninguém;
  - "Adicionar à fila" vai para o fim;
  - se os dois aparelhos usam o mesmo servidor, a música entra na hora;
  - se não, vai como arquivo, uma por vez, e o andamento aparece na fila.
- **Fila da Festa no painel de fila**, com quem pediu cada música. Tocar numa
  delas pula para ela. O botão **"Adicionar à Festa"** busca nas músicas do dono
  ou manda um arquivo do aparelho, e funciona também para quem entrou sem conta.
- **O que é do dono fica com o dono.** No convidado, aleatório, repetir, volume,
  rádio, Modo DJ e favoritar não aparecem. O timer para dormir tira o convidado
  da Festa, em vez de pausar a música de todo mundo.
- **Ao sair, a fila volta** pausada onde estava. Escolher "Este aparelho" ou
  outro aparelho no menu de aparelhos também sai da Festa.
- A capa da música atual chega em tamanho grande na tela cheia.

### Correções da Festa

- **No computador, entrar pela lista de Festas por perto falhava** com "o
  pedido não foi aceito". A descoberta pegava um endereço IPv6 de uma rede
  virtual (do Docker, por exemplo) que não conecta. Agora usa o endereço IPv4.
- **"Seu endereço" mostra a porta certa** quando outra cópia do app está aberta
  no mesmo computador.
- Quem quer tudo novo precisa atualizar os dois aparelhos. Um aparelho com a
  versão antiga ainda entra, mas sem pular para uma música da fila e sem o
  "adicionar no fim".

## v1.4.1

### Música trocada no servidor volta a tocar

- **Quando o servidor troca uma música por outro arquivo** (um MP3 trocado
  pela versão FLAC, por exemplo), o Navidrome dá a ela um id novo. A fila, as
  listas abertas antes e os downloads continuavam com o antigo, e tocar dava
  "formato não reconhecido". Agora, se uma música não toca, o app procura a
  versão atual dela no servidor (pelo ISRC, pelo título, pelo artista e pela
  duração) e toca essa, do ponto onde parou. Só mostra o erro se não achar
  nenhuma. Ele também atualiza o resto da fila, para não engasgar uma por uma.
- **Erro do servidor não vai mais para o cache.** A resposta de erro que o
  servidor manda no lugar da música era guardada como se fosse ela, e a música
  ficava estragada até o cache girar. O que ficou guardado assim é baixado de
  novo.

### Rádio

- **Cada método volta a dar a sua lista** mesmo quando a música de partida
  ainda não foi analisada (recém-trocada ou nova). Antes, os sete métodos davam
  as mesmas músicas. Agora a parecida mais próxima que tem análise faz o papel
  dela. O app também busca as análises novas sozinho quando encontra uma
  música sem.
- Para quem usa o AudioMuse: os scripts de manutenção passam a exportar as
  análises de hora em hora e pedem a análise das músicas novas (ver README).

### Monkey's Audio pelo streaming

- **`.ape` grande vindo do servidor não falha mais no começo** com "short
  read": o app espera o pedaço inteiro chegar antes de decodificar.

## v1.4.0

### Todos os formatos de música

- **Opus agora toca**, em `.opus`, `.webm` (o áudio do YouTube), `.mka` e
  `.mp4`. Ele é decodificado no próprio app, com a biblioteca de referência
  (libopus). Antes, música em Opus dava "formato não suportado".
- **Formatos de audiófilo, sem perda nenhuma:**
  - DSD (`.dsf` e `.dff`, o formato do SACD), convertido para PCM de 88,2 kHz;
  - Monkey's Audio (`.ape`);
  - WavPack (`.wv`).
  E MP2/MP1.
- **Formatos que o app não lê** (WMA, Musepack, TTA, AC-3, DTS, HE-AAC, AAC
  5.1…) o Navidrome converte na hora. Agora isso também acontece sozinho
  quando o problema só aparece ao abrir o arquivo, como um `.m4a` com HE-AAC:
  o app troca para a conversão em vez de dar erro.
- **No computador**, músicas do aparelho nesses formatos tocam pelo ffmpeg do
  sistema, se houver um. O pacote `.deb` já recomenda instalar.
- **Músicas do aparelho:** a biblioteca local passa a achar esses formatos e
  a ler as tags e a duração deles.

### Seek no ponto exato

- **Pular para um ponto da música cai exatamente lá**, em todos os formatos.
  Antes, o Vorbis caía 23 ms adiantado e o Opus em WebM 5 ms, e o MP3 e o AAC
  davam um estalinho logo depois do pulo. As transições do AutoMix que
  começam no meio da música também ficam alinhadas na batida.

### BK Analyzer

- **Analisa os formatos novos.** Se o original não abrir, ele analisa a mesma
  conversão que o app toca nesse caso. Para valer, atualize o coordenador e os
  trabalhadores.

## v1.3.0

### Atualização automática

- **O app procura versão nova sozinho.** Ao abrir, pergunta ao GitHub qual é o
  último release; se for mais novo, avisa com as novidades e atualiza: no
  Android abre o instalador do sistema, no AppImage troca o arquivo, no `.deb`
  pede a senha, instalado pelo `install_linux.sh` troca a pasta e no Windows
  roda o instalador quieto — e o app volta a abrir já na versão nova. No
  iPhone só avisa, com o link.
- **Pode baixar em segundo plano** (nunca nos dados móveis) e só perguntar na
  hora de instalar. O arquivo é conferido com o SHA-256 que o GitHub publica.
- Opções em Ajustes → Sobre → Atualizações, com o botão "Procurar agora".

### Festa

- **Festa por Bluetooth consertada e sem depender do Google.** Em celular novo
  a Festa não achava ninguém por Bluetooth (faltava a permissão de localização
  que o Google exige). E agora tem a chave "Bluetooth sem Google Play
  Services": funciona em LineageOS, Huawei e afins, achando sozinho ou
  escolhendo um celular pareado. Música mandada por Bluetooth tem progresso de
  verdade e não trava mais.
- Depois de uma recusa ou de a conexão cair, o convidado volta a procurar
  sozinho, e o mesmo dono não aparece duas vezes na lista.

### Rádio

- **A rádio não se perde mais.** Ela guarda a música de onde começou e a
  vizinhança dela, em vez de ir pulando de parecida em parecida até virar
  outro estilo. Música recém-adicionada que o AudioMuse ainda não conhece
  começa a rádio pela música anterior, em vez de cair em sugestões genéricas.
- **Artista repetido:** escolha entre variar (nada do mesmo artista nas
  últimas 5), só não repetir em seguida, ou à vontade. Na folha da rádio e
  nos ajustes de recomendação.
- **"Mesmo estilo musical" ficou mais certeiro:** usa o modelo de áudio e
  texto do AudioMuse (CLAP), que entende estilos que os rótulos de gênero não
  cobrem (o latino e o brasileiro, por exemplo).
- Com a recomendação no aparelho ligada, os vetores não carregavam ao abrir o
  app, e todos os métodos davam as mesmas músicas. Escolher um método contado
  no aparelho agora já liga a análise guardada.

### AutoMix

- **O eco não corta mais o final da música.** A troca com eco saía até ~8 s
  antes do fim e jogava fora compassos que ainda tinham música. Agora a música
  toca até o último compasso com som, e a cauda do eco segue depois do fim do
  arquivo.

### Mais leve

- A análise do AutoMix usa metade da memória e devolve ao sistema o que usou.
- Música pausada não acorda mais o processador o tempo todo (no Android isso
  ajudava o sistema a fechar o app em segundo plano).
- A posição da fila é gravada à parte: regravar a fila inteira a cada 15 s
  dava um engasgo de tempos em tempos.
- Mini player, disco de vinil e fundo desfocado redesenham só o que mudou.

### Corrigido

- **O app travava (ANR) quando a capa demorava a baixar** com a notificação de
  música aberta: a tela esperava a capa. Agora a capa carrega por fora, e
  sem rede a música só fica sem capa.
- Quando a consulta do tipo de rede falhava, sobrava um erro solto no registro
  de diagnóstico.

### Carro

- **A capa aparecia cinza no carro.** Ela ia como `file://` apontando para o
  cache privado do app: a notificação do celular lê, porque é o próprio app, o
  Android Auto não, porque é outro app. E com ela sumia a cor — o carro tira o
  destaque da tela da cor dominante da capa. Agora vai pelo provedor
  `content://`, que os dois leem.
- **A tela do carro era uma lista corrida.** Agora o Início vem em blocos com
  título, o que não tem capa não reserva mais um quadrado grande e vazio, e
  entraram artistas e gêneros.
- **As abas do carro saem das que você escolheu no app**, na mesma ordem,
  tirando o que não serve dirigindo.
- **O app passou a funcionar em carro com Android de fábrica** (Automotive OS —
  Volvo, Polestar, Renault, GM novos). Ele declarava só o Android Auto, e o
  carro nativo procura outro aviso, no serviço: sem ele o app nem aparecia na
  lista de fontes de música.

## v1.2.0

Tudo nesta versão é do **disco de vinil** (modo de capa Vinil, em
Personalizar → Tocando agora).

### Mudou

- **O disco tem rolamento.** Soltar o dedo não para mais o disco: **larga** ele.
  Ele segue no embalo e vai perdendo velocidade até voltar ao normal, então o
  ponto de chegada depende do giro e não de onde você soltou. Vale nos dois
  sentidos, e soltar com ele quase parado faz ganhar rotação, como um prato.
  Pegar o disco no meio do deslize continua de onde ele estava.
  - Novo ajuste **Rolamento do disco** (0 = para na hora, como antes) e **forma
    da desaceleração**: rolamento (constante), vinil (freia forte e vai
    encostando) ou freio no fim.
- **A memória do disco agora tem o tamanho da faixa**, e não 12 s fixos: do fim
  da música dá para voltar girando até o começo. É guardada em 16 bits (metade
  da RAM, sem diferença audível) com teto de 64 MB — quase 6 minutos a 48 kHz.
  - Novo ajuste **Quanto dá para voltar girando**: a música inteira, 3 min,
    1 min ou 12 s, para quem quer poupar memória.
- **A memória passa a encher desde que a tela do vinil abre**, e não só durante
  o gesto.

### Corrigido

- **Voltar o disco não tocava nada.** A memória chegava junto com a mão — ou
  seja, nascia vazia justo no instante do gesto. Só dava som o que a própria mão
  tivesse adiantado antes de virar. Para frente funcionava porque ali quem serve
  é o decodificador, não a memória.
- **Voltar só alcançava uns 2 segundos.** Soltar o disco dá um seek, o seek
  troca o deck, e a memória era indexada pelo contador do deck: cada gesto
  começava do zero. Agora o índice é o tempo da música e atravessa os seeks.
- **O deslize tinha duração fixa**: jogar o disco com força ou de leve levava os
  mesmos 0,6 s, o que não é rolamento nenhum. Agora o ajuste fixa a
  desaceleração e o tempo sai da força do arremesso.

### Limite que continua valendo

O que dá para voltar é o que **já tocou** desde que a tela do vinil abriu. Pular
para o fim de uma música que não rodou não deixa passado atrás dela.

## v1.1.0

### Girar o disco de vinil

No modo de capa **Vinil**, a capa virou o controle: gire com o dedo (ou o
mouse) para procurar o ponto da música, para frente e para trás.

- **O som acompanha o giro.** A agulha lê o áudio num índice fracionário, com
  interpolação: acelerar sobe o tom, desacelerar desce e girar ao contrário
  toca de trás para frente. É o som de um disco de verdade — e é por isso que o
  time-stretch do AutoMix não servia aqui, já que ele *segura* o tom.
- **12 s do que já tocou ficam guardados**, e o disco vai guardando mesmo sem
  ninguém na mão: pegar e voltar na hora já toca.
- **Disco parado na mão não faz som**, e ao soltar a música volta de onde a
  agulha ficou.
- **Calar é sempre temporário:** chegando mais áudio decodificado, saindo da
  parede da memória ou voltando para baixo do limite, a agulha volta a tocar
  sozinha.
- A **fila de progresso acompanha** o disco, e o tempo de destino aparece sobre
  ele com o quanto andou.

Tudo isso em **Personalizar → Tocando agora**, e tudo desligável:

| ajuste | o que faz |
|---|---|
| **Girar o disco para procurar** | a mecânica inteira; desligado, fica só a capa redonda |
| **Som do disco girando** | o som acompanha o giro; desligado, a música só emudece enquanto se procura |
| **Música por volta do disco** | de 0,1 s a 4 s. O padrão, 1,8 s, é a volta de um LP de 33⅓ RPM: girando no ritmo de um disco de verdade, o tom sai certo |
| **Até onde a agulha aguenta** | de 2× a 16× a velocidade normal; acima disso ela levanta |
| **Sem limite** | a agulha nunca levanta: o giro inteiro sai no som |

### Festa

- **Controlar de dentro do player**, sem ir na aba: uma faixa aparece enquanto
  há Festa e some quando você sai. O dono vê quantos estão na sala e encerra
  dali; o convidado vê de quem é a Festa e sai dali. A fila do player mostra a
  fila da Festa quando você é convidado.
- **Entrar pelo QR code lido pela câmera do próprio celular** — nada de
  scanner dentro do app.
- **Entrar digitando o endereço**, para quando a descoberta automática não
  alcança.
- **Achar os outros por Bonjour**, além do broadcast: é o que faz o iPhone
  aparecer para o PC e vice-versa.

### Consertos

- Tema escrito à mão com texto onde devia ter número (`"radius": "999"`)
  **derrubava o app** em vez de cair no padrão.
- No iPhone, o motor de áudio não ligava: os frameworks que ele precisa
  (`AudioToolbox`, `AVFoundation`, `CoreAudio`) passaram a ser declarados no
  podspec, porque na hora de juntar tudo quem manda é o Xcode.

## v1.0.0

Primeira versão publicada, com os programas prontos para Windows, Linux
(`.deb` e `.AppImage`), Android e iPhone.
