# Estudo: ProPresenter e Holyrics → ideias para o GC

> Feito em 13/12/2026 no computador da mídia da NIB Grande Circular (PC Windows `DESKTOP-KNAMDR2`).
> Exploração **só de leitura**: nada foi salvo, apagado, importado, exportado nem posto no ar. Janelas de configuração foram abertas e fechadas sem mudar nada. O único diálogo de "Salvar alterações?" (editor de música vazio do Holyrics) foi respondido com **Não**.
> Prints em `claude/estudo-prints/` (prefixo `pp-` = ProPresenter, `hr-` = Holyrics).
>
> Observação: os documentos `claude/gc-gerador-de-caracteres.md` e `claude/gc-revisao-codex.md` **não estão no repositório** (o `main` só tem `gc/`, `sonhodenatal/` e `index.html`) nem neste PC. A coluna "já temos?" abaixo foi conferida direto no código (`gc/index.html` e `gc/saida.html`).

---

## Resumo em 1 minuto

- **ProPresenter 7** (versão em uso aqui): forte em **camadas e limpeza** (F1 limpa tudo, F2–F7 limpam camada por camada, "grupos de limpeza" configuráveis), **tela de palco montável** (slide atual + próximo + relógio + timers + mensagem só para o palco), **atalhos por letra para pular para Verso/Refrão/Ponte**, **editor de refluxo** (editar a letra toda como texto corrido) e **várias saídas com funções diferentes**. Aqui na igreja ele está sem Bíblia instalada: a Bíblia sai pelo Holyrics.
- **Holyrics 2.30 (grátis)**: forte em **facilidade para voluntário**: Bíblia com grade colorida de livros e **até 3 versões lado a lado**, **busca por palavra** na Bíblia, **favoritos e histórico**, **"leitura alternada" (Igreja/Dirigente)**, **mensagens prontas com campos para preencher** (chamar pessoa, carro, Kids, berçário), **contagem regressiva que chama o próximo item sozinha**, **controle pelo celular com senha por tipo de função** e **várias saídas HTML, cada uma filtrando o que mostra**.
- **O GC já cobre a maior parte do básico** (roteiro, músicas com partes e atalhos V/C/P/B/T/F/I, Bíblia com grade colorida e playlist de versículos, tarjas, logos, mídia com loop e "sair do ar no fim", timer, placar, agendamento, saída Telão/Transmissão/Retorno, F1 = limpar tudo).
- **O que mais vale trazer agora** (pouco esforço, muito ganho): **mensagens prontas com campos** (chamar pais no Kids, carro mal estacionado), **limpar por camada com tecla e botões grandes**, **histórico e favoritos na Bíblia**, **mensagem só para o palco**, **contagem que entra sozinha no próximo item** e **duas versões da Bíblia ao mesmo tempo**.

---

## (a) Mapa de funções

### ProPresenter 7 (Windows, em português)

**Barra de cima (vistas):** Pesquisar · Texto · Tema · **Mostrar** (operação) · **Editar** · **Refluxo** · **Bíblia** · **Mais** (Editor de palco, Editor de tema, Editor CCLI, Editor de suportes, Editor de máscara) · ProContent · Mídia · **Público** e **Palco** (bolinhas verdes = saída ligada) · **Looks** ("Padrão": combinações de quais telas mostram o quê) · Ativo.

**Tela "Mostrar" (operação no culto)** – `pp-01`
- Esquerda: **Biblioteca** (Aladdin, VP 2026) e **Playlists** (Regressiva 2, Live, VP 2026, ALADDIN 2026); embaixo, os itens da playlist escolhida (ex.: O AMOR DE DEUS, Quem Nos Separará, TEU AMOR NÃO FALHA, MINHA PAZ). Um "+" cria **cabeçalho** (separador) ou **espaço reservado** na playlist.
- Centro: slides da música em grade, cada um com o nome do **grupo** (Verso, Refrão…) e cor. Clicar no slide = vai para o ar (não tem "prévia" separada: é direto).
- Rodapé do centro: alternar grade / texto / lista, tamanho das miniaturas.
- Faixa de baixo: **Mídia** (vídeos e imagens; ex.: "Regressiva 5min_Full" com ícone de repetir, "Entrada 1: PROJEÇÃO" = câmera/entrada ao vivo) com transição de 0,2 s e filtro.
- Direita em cima: **monitor de saída** com medidor de áudio, coluna de ícones por camada (áudio, anúncios, suportes, mensagens, slide, mídia, entrada de vídeo) e um **✕ para limpar**; abaixo, pré-visualização da **Tela de palco**.
- Direita embaixo, abas: **Áudio** (bin de áudio/playlist de músicas de fundo), **Palco** (escolher layout do palco + **"Mensagem de palco"** que só o palco vê), **Temporizadores** (ex.: "Contagem regressiva do segmento 5:00", "Contagem regressiva pré-show para 5:00 AM", "Cronômetro de jogo 15:00", cada um com ▶ e reset), **Mensagens**, **Suportes** (props: elementos fixos por cima, tipo logo ou faixa), **Macros** (um botão que faz várias ações). `pp-11`

**Menu Apresentação (atalhos de operação)** – `pp-02`
| Ação | Tecla |
|---|---|
| Próximo / anterior slide | → / ← |
| Próximo / anterior fundo (mídia) | Alt+→ / Alt+← |
| **Limpar grupos → Limpar tudo** | **F1** |
| Configurar grupos de limpeza… | – |
| Limpar slide (texto) | F2 |
| Limpar mídia | F3 |
| Limpar suportes | F4 |
| Limpar áudio | F5 |
| Limpar mensagens | F6 |
| Limpar anúncios | F7 |
| Limpar para o logotipo | F12 |
| Mostrar apresentação acionada | Ctrl+L |
| **Mostrar slides apenas nas telas do palco** | Ctrl+0 |

**Mapeamento de teclas (Editar → Mapeamentos de teclas, Alt+K)** – `pp-06`
Tecla por **grupo** da música: Verso = A (Verso 2 = S, 3 = D, 4 = F, 5 = G, 6 = H), Refrão = C (2 = X, 3 = Z), Ponte = B (2 = N, 3 = M), Pré-refrão = P, Tag = T, Introdução = I, Fim = E, Outro = O. Tudo editável, com filtro "Conflitos".

**Menu Visualizar** – `pp-03`: Mostrar (Ctrl+S), Editor de apresentação (Ctrl+E), Editor de refluxo (Ctrl+R), Bíblias, **Playlist contínua**, Caixa de áudio, Palco, Cronômetros, Mensagens, Suportes, Macros, Timecode, Centro de Planejamento, Caixa de mídia, Calendário, Paleta de ações, Padrões de teste.

**Menu Telas** – `pp-04`, `pp-12`: Público (ativar Ctrl+1, aparência), Palco (ativar Ctrl+2, escolher layout: "Tela Dividida"), Editar layouts, **Configurar telas**. Aqui existem 2 telas públicas: **"Tela" (saída "ProPresenter Gc", 1080p30)** e **"GC Mídia"**, mais 1 tela de palco. Cada saída tem abas Hardware / Cor / Fixação de canto / **Chave alfa** (saída de transparência para mixer).

**Editor de apresentação** – `pp-07`: canvas 1920×1080 com objetos, lista de slides por grupo; painel direito com abas **Apresentação** (fundo, tamanho, transição, **direitos autorais: título, artista, autor, álbum, editora, CCLI, ano, arte + "mostrar na tela"**), **Slide** (ativado, **tecla de atalho do slide**, **rótulo com cor**, gráfico de acordes, **ação de mídia**, **ação de entrada de vídeo**) e **Compilação** (modelo de tema). "Notas de slides" para o operador.

**Editor de refluxo** – `pp-08`: a letra inteira como **texto corrido** à esquerda (cada slide um bloco) e as miniaturas à direita; botão "Inserir quebra de slide". Editar letra fica igual a editar um documento.

**Editor de palco** – `pp-09`, `pp-10`: layouts ("Current + Next Text", "Tela Dividida"). Objetos disponíveis: Slide atual (texto/imagem), Próximo slide, Pré-visualização da tela, **Gráfico de acordes**, **Mensagem de palco**, Planning Center, **Cronômetros**, **Relógio do sistema**, **Contagem regressiva de vídeo**, Contagem de áudio, Marcador de reprodução, Timecode, Grupo, Etiqueta, Status da captura, Forma, Texto.

**Editor de tema** – temas com modelos de slide prontos (Title & Subtitle, Title, Quote, Main Point…).

**Preferências** – `pp-05`: Geral (logotipo, **exibição de direitos autorais**: no primeiro/último/todos os slides, licença CCLI), Telas, **Importar** (comportamento padrão de imagem/vídeo/áudio ao importar: repetir, próximo, segurar no último quadro), **Grupos** (nomes e cores de grupos e rótulos), Entradas (câmeras/capturas), **Rede** (API, **ProPresenter Remote** com senha de Controlador e de Observador, **aplicativo de palco**, Link entre máquinas), Sincronizar (pasta de repositório), Serviços (Planning Center, MultiTracks, SongSelect), Áudio (saídas, atraso, **SDI e NDI**), Avançado, Dispositivos (MIDI), Atualizações.

### Holyrics 2.30 (grátis)

**Tela principal** – `hr-01`
- Esquerda, abas: **Letras** (busca Ctrl+F), **Texto**, **Áudio**, **Vídeo**, **Imagem**, Arquivos e **⚠ Mensagem Personalizada** (alertas prontos).
- Centro: barra de ícones (apresentar ▶, próximo ⏭, adicionar à lista, conferir, editar ✎, grade ▦, áudio ♪, excluir) + **Histórico** do que foi mostrado + slides do item atual.
- Centro direito: **VLC Player** (tocar áudio/vídeo com -10/+10/-30/+30 s, repetir, volume, mandar para a tela), **prévia ao vivo**, chave **"Salvar tema para música"** e botão **Configurações de exibição**.
- Direita: **Anotações**, listas **Letras / Mídia** da programação ("Temporário" = lista do culto), **Temas** em miniatura (clique troca o fundo/estilo).
- Atalho grande **"Ir para Bíblia" (F7)** e ícone de mensagem rápida.

**Menus**
- **Arquivo**: Ir para Bíblia (F7), Abrir, Salvar, Arquivos recebidos, Configurações (Ctrl+Shift+C), Configurações de exibição (Ctrl+Shift+E), Holyrics Plan, Sair.
- **Novo**: Música (Ctrl+1), Tema (Ctrl+2), Grupo, Culto, Evento, Integrante, Função, Time, Texto.
- **Editar**: Grupos, Cultos, Eventos, Integrantes, Função, Time (gestão de equipe/escala).
- **Música**: pesquisar letra na internet (holyrics.com), salvar apresentação, importar/exportar, remover duplicados, remover em lote, itens arquivados.
- **Tema** – `hr-02`: abrir, importar/exportar em lote, salvar tema atual, editar em lote, orientação, plano de fundo, **tags**, filtro, **automatização**, exibir plano de fundo.
- **Anúncios**: Criar/Editar, **Apresentar (Ctrl+Shift+A)** – rodízio de avisos.
- **Escala**: ver/editar por integrante ou por função.
- **Relatório**: **músicas tocadas**, escala, atividades.
- **Ferramentas** – `hr-03`: Apresentação de imagem, PowerPoint, **Contagem regressiva (Ctrl+Shift+R)**, **Apresentação automática**, **Simular projeção**, **Logo**, **Tarefas agendadas**, **Múltipla escolha**, **Sorteio**, MIDI, Plugin, Web Service, Backup. Em "Diversos": perguntas/enquete via Telegram, **Gatilhos**, **Regras (execução condicional)**, Script, API, Módulos, JavaScript, Criar imagem, Variáveis do sistema, **Congelar tela (Ctrl+Shift+F)**, Relatório de atividades, **Placar**.
- **Janelas** – `hr-04`: Favoritos (Ctrl+Shift+B), Módulos, **Painel de comunicação (Ctrl+Shift+T)**, Chat, **Ao vivo (retorno) (Ctrl+Shift+L)**, layout, cor.
- **Compartilhar**: sincronização em nuvem, **receber atualização do celular**.

**Configurações de exibição (saídas)** – `hr-05`, `hr-06`
- Abas de saída: **Público**, **HTML – Imagem**, **HTML 1**, **HTML 2**, **HTML 3** (saídas web para OBS/vMix/navegador) + **Multiview** + **NDI** + Identificar.
- Público: slide inicial, copyright, efeito de transição, descrição do slide, contador de slides, informações adicionais, ocultar tela, **editar posição da tela**, **Vertex Mapper** (projeção em superfície).
- Cada saída HTML tem **"Visão do Palco"** (mostra a 1ª linha do próximo slide no fim do atual), maiúsculo, remover quebra, comentário, próximo versículo e **caixinhas do que essa saída mostra: Letras / Bíblia / Alerta / Texto / Imagem / Anúncios** + qual tradução da Bíblia.

**Bíblia (F7)** – `hr-07` a `hr-10`
- **Grade de livros colorida por grupo** (Pentateuco marrom, Históricos laranja, Poéticos vermelho, Profetas roxo, Evangelhos azul, Atos azul-claro, Cartas verde, Apocalipse verde-limão), grade de **capítulos** e grade de **versículos** em botões grandes.
- **Três versões ao mesmo tempo** (ACF / NVI / A21), cada uma com ✓ para ligar/desligar.
- "**Digite uma tecla para localizar rapidamente o versículo**" (digitação direta tipo "jo 3 16").
- **Favoritos** e **Histórico** de passagens.
- **Busca por texto** (`hr-10`): frase exata, palavra inteira, todas / qualquer palavra, Bíblia toda / AT / NT / um livro, em quais versões, ordenar, quantos resultados.
- Configurações (`hr-08`): maiúsculo, só referência, **2ª e 3ª versão**, número do versículo, separador de vários versículos/versões, posição e formato da referência, **"Leitura alternada"** (`hr-09`: divide os versículos entre "Igreja" e "Dirigente", com sublinhado/cor), layout das grades.
- Menu Versão: padrão, **alternar auxiliar 1/2**, atalhos, ocultar, baixar/importar versões.

**Mensagem personalizada (alertas)** – `hr-11`
Modelos prontos: **Chamar pessoa**, **Carro**, **Kids**, **Baby**. Cada modelo é um texto com **campos** (ex.: `[função] [nome], favor comparecer [local].`) e uma lista de variáveis reutilizáveis (nome, modelo, cor, placa, número, função, local, motivo_carro…). O operador só preenche os campos e manda.

**Contagem regressiva** – `hr-13`: por **tempo** (min:s) ou **hora exata**; **texto antes / texto depois** ("para iniciar o culto"); tamanho, zero à esquerda, ocultar minuto zero; **"Próxima apresentação"** (quando zera, entra sozinho o próximo item); início agora ou num horário; tema; salvar nos **favoritos**.

**Editor de música** – `hr-14`: digitar/colar a letra (linha em branco = novo slide) com **prévia ao vivo dos slides ao lado** ("ver como": Público/outras saídas); campos título, artista, anotação, autor, copyright; **Extra: Tom, BPM, compasso e links de voz/playback** (YouTube, Spotify etc.).

**Configurações gerais** – `hr-12`
- **Controle pelo celular com senha por função**: senha para exibir letra/alerta, senha só para Bíblia, senha para atualizar arquivos, senha para áudio/vídeo/imagem/favoritos, envio de arquivo ao PC; acesso sem senha por aparelho autorizado; ligar/desligar controle remoto e transmissão de slides para o app.
- Layout, Exibição (**"Tela preta" F10**, F8/F9/F10 para modos de tela, remover frases repetidas, cursor oculto), Papel de parede, Diversos, Tela (Público), **API Server** (local e web), Avançado.

---

## Como o operador trabalha no culto (comparativo prático)

| Momento | ProPresenter | Holyrics | GC hoje |
|---|---|---|---|
| **Preparar o culto** | Playlist com cabeçalhos e espaços reservados | Lista "Temporário" + Escala | Roteiro/programação com playlist ✔ |
| **Música** | Clicar no slide = no ar; letras A/S/D…/C/X/B/P para pular de parte; arranjos por grupo | Clique/Enter; prévia ao vivo | Prévia + Enter; atalhos V/C/P/B/T/F/I; interlúdio "." ✔ |
| **Editar letra** | Refluxo (texto corrido) + editor visual | Texto com prévia ao lado | Texto com [Parte] ✔ (sem prévia ao lado) |
| **Bíblia** | (não instalada aqui) | F7, grade colorida, digitar "jo 3 16", 3 versões, busca por palavra, favoritos, histórico | Grade colorida, digitar, prévia/ar, playlist de versículos ✔; falta 2ª versão, busca por palavra, histórico/favoritos |
| **Nomes/tarjas** | Mensagens/suportes | Texto/alerta | Tarjas com galeria ✔ (o GC é melhor aqui) |
| **Avisos de emergência** (Kids, carro) | Mensagens com campos | Mensagem personalizada com variáveis | ✘ não tem modelo com campos |
| **Mídia/vídeo** | Bin de mídia, repetir, segurar último quadro, transição | VLC Player com ±10/30 s | Imagem/PDF/vídeo, loop, sair no fim, mixer de áudio ✔ |
| **Timer** | Vários timers nomeados, contagem até horário, cronômetro | Tempo ou hora exata, texto antes/depois, chama próximo | Timer ✔; falta "ao zerar, chama o próximo" |
| **Palco/retorno** | Layout montável, atual+próximo, relógio, timers, **mensagem de palco** | "Visão do palco" com 1ª linha do próximo | `?modo=retorno`: atual + próximo + nome + relógio + timer ✔; falta mensagem só para o palco |
| **Limpar** | F1 tudo; F2–F7 por camada; grupos de limpeza; F12 logo | F10 tela preta, congelar tela | F1 = limpar tudo, Esc tira, "LIMPAR TUDO" ✔; falta limpar por camada com tecla |
| **Saídas** | Várias telas, chave alfa, NDI, Looks | Público + 4 HTML com filtro por tipo + NDI | Telão / Transmissão / Retorno, `&camadas=letra`, `&fundo=verde` ✔ |
| **Celular** | ProPresenter Remote (controlador/observador) | App com senha por função | Sala com link (PeerJS) — sem controle remoto simplificado |

---

## (b) Função → já temos no GC? → como trazer

Legenda: ✔ tem · ◐ tem em parte · ✘ não tem

| # | Função (de onde veio) | GC? | Como trazer |
|---|---|---|---|
| 1 | Limpar tudo com uma tecla (PP F1) | ✔ | Já existe (F1 + botão LIMPAR TUDO). |
| 2 | **Limpar por camada com tecla** (PP F2–F7) | ◐ | Botões "Tirar" existem por aba; criar faixa fixa no rodapé com 5 botões grandes e coloridos **Letra · Tarja · Mídia · Logo · Avisos** + teclas F2–F6. Mostrar ao lado de cada um uma bolinha vermelha quando está no ar. |
| 3 | Grupos de limpeza configuráveis (PP) | ✘ | Depois do item 2: opção "Limpar tudo menos o logo" (o mais usado). |
| 4 | Limpar para o logo (PP F12) | ◐ | Botão "Só o logo" = tira tudo e põe o logo da igreja. |
| 5 | Atalhos por parte da música (PP A/C/B…) | ✔ | Já tem V/C/P/B/T/F/I. Ideia extra: **Verso 2/3 com número** (V2 = "V" depois "2"). |
| 6 | Mostrar o atalho no próprio slide | ◐ | Escrever a letra do atalho (C, V…) no cantinho de cada miniatura, como o PP mostra o nome do grupo com cor. |
| 7 | Editor de refluxo / prévia ao lado (PP, HR) | ◐ | No editor de música, mostrar à direita as miniaturas dos slides enquanto digita (sem salvar). |
| 8 | **Tom, BPM e links na música** (HR Extra) | ✘ | Campos opcionais "Tom" e "Link" no cadastro; o Tom aparece no **retorno**, para a banda. |
| 9 | Copyright/CCLI no 1º ou no último slide (PP, HR) | ◐ | Já existe "Início com nome+artista". Adicionar opção "mostrar autor no fim". |
| 10 | Bíblia com grade colorida e digitação (HR) | ✔ | Já existe. |
| 11 | **Duas versões ao mesmo tempo** (HR até 3) | ✘ | Escolher "versão 2" no modelo do versículo; a saída mostra os dois textos, um embaixo do outro (ou lado a lado em tela dividida). As versões já estão em JSON (`alm1911`, `blivre` + importadas). |
| 12 | **Histórico e favoritos da Bíblia** (HR) | ✘ | Guardar em `localStorage` as últimas 20 passagens que foram ao ar; ⭐ para fixar. Uma linha de "chips" clicáveis acima da grade. |
| 13 | **Busca por palavra na Bíblia** (HR) | ✘ | Caixa "procurar palavra" que varre o JSON da versão (é rápido no navegador); filtros AT/NT/livro; clicar abre a passagem. |
| 14 | **Leitura alternada Igreja/Dirigente** (HR) | ✘ | No versículo, opção "leitura alternada": ímpares com etiqueta **Dirigente**, pares com **Igreja** (cor diferente). Ótimo para leituras responsivas e Salmos. |
| 15 | Playlist de versículos (preparar a pregação) | ✔ | Já existe. Pode receber os favoritos (item 12). |
| 16 | **Mensagens prontas com campos** (HR "Chamar pessoa/Carro/Kids/Baby") | ✘ | Nova seção em **Avisos**: modelos com campos. O voluntário toca em "Kids", digita só o nome da criança e o **local**, e manda. Modelos iniciais: Chamar pessoa, Carro (cor/modelo/placa), Kids, Berçário. Sai como faixa piscante no topo, some sozinha depois de X segundos ou quando tirar. |
| 17 | Mensagem só para o palco (PP "Mensagem de palco") | ✘ | Campo no painel "Recado para o palco" que aparece **só** em `?modo=retorno` (ex.: "+2 minutos", "Repete o refrão", "Encerrar"). Botões rápidos com recados prontos. |
| 18 | Tela de palco montável (PP) | ◐ | O retorno já tem atual + próximo + relógio + timer. Adicionar 2–3 **layouts prontos** (só letra grande / letra + próximo / relógio gigante) em vez de editor livre. |
| 19 | "Visão do palco": 1ª linha do próximo slide (HR) | ◐ | Opção no retorno de mostrar só a 1ª linha do próximo (economiza espaço). |
| 20 | Timers nomeados múltiplos (PP) | ◐ | Hoje há um timer. Permitir salvar 3–4 timers prontos ("Pregação 40 min", "Louvor 20 min", "Início às 19:00") como favoritos. |
| 21 | **Contagem que chama o próximo item ao zerar** (HR) | ✘ | No timer/contagem, opção "Ao terminar: ▶ próximo do roteiro" (já existe "Próximo do roteiro"). |
| 22 | Contagem até horário + texto antes/depois (HR) | ◐ | O GC tem contagem nos logos, mas não achei no código "contar até um horário" nem "texto depois". Adicionar os dois ("faltam 5:00 para iniciar o culto"). |
| 23 | Comportamento padrão de vídeo (PP Importar: repetir/segurar/próximo) | ◐ | Já tem loop e "sair do ar no fim". Faltam "segurar no último quadro" e "ir para o próximo do roteiro" quando termina. |
| 24 | Pular ±10 s no vídeo (HR VLC) | ✘ | Botões −10 s / +10 s no mixer do vídeo (útil quando o vídeo começa com silêncio). |
| 25 | Música de fundo/playlist de áudio (PP bin de áudio) | ◐ | O mixer toca o som do vídeo. Uma "trilha de fundo" (lista de áudios em sequência com fade) ajuda no pré-culto. |
| 26 | Saídas com filtro do que mostram (HR HTML 1–3) | ✔ | Já existe `&camadas=letra`. Fazer um **gerador de link com caixinhas** (Letra, Bíblia, Tarja, Avisos, Mídia, Logo) para não ter que decorar parâmetros. |
| 27 | Chave alfa / fundo verde (PP) | ✔ | `&fundo=verde` e saída transparente já existem. |
| 28 | NDI (PP, HR) | ✘ | Navegador não gera NDI direto. Manter o fluxo atual (OBS/vMix captura a página). Só documentar. |
| 29 | **Controle pelo celular com nível de acesso** (HR) | ◐ | O painel abre no celular, mas é cheio. Criar `controle.html?sala=` simplificado: botões grandes Próximo / Anterior / Tirar, e um modo "**só Bíblia**" e outro "**só avisos**" (com PIN de 4 dígitos). |
| 30 | Observador / palco no celular (PP Observador) | ◐ | O retorno já pode abrir no celular. Divulgar o link com QR Code (o GC já tem gerador de QR). |
| 31 | Histórico do que foi ao ar (HR) | ✘ | Lista lateral "Já foi ao ar" com horário; clicar repete. Também serve de relatório. |
| 32 | **Relatório de músicas tocadas** (HR) | ✘ | Guardar data + música a cada culto; tela "Relatório" com as mais cantadas no mês (ajuda o ministério de louvor e o CCLI). |
| 33 | Anúncios em rodízio (HR Apresentar anúncios, PP anúncios) | ◐ | Avisos e faixa existem. Adicionar "rodízio automático" de imagens/avisos a cada N segundos no pré-culto (já tem PDF/imagem: falta o automático). |
| 34 | Congelar tela (HR) | ◐ | "Segurar" já existe na mídia. Opção global "Congelar saída" para editar sem o público ver. |
| 35 | Tela preta (HR F10) | ◐ | Botão "Tela preta" (fundo preto em tudo, sem apagar o que está carregado). |
| 36 | Macros (PP) | ✘ | Mais adiante: botão "Início do culto" que faz várias coisas (tira logo, põe tarja do pastor, toca vinheta). O roteiro já resolve parte disso. |
| 37 | Looks (PP) | ✘ | Mais adiante: perfis prontos tipo "Culto normal" / "Só transmissão" que ligam e desligam camadas por saída. |
| 38 | Sorteio / múltipla escolha / placar (HR) | ◐ | Placar já existe. Sorteio simples (nome na tela) pode entrar com o placar, em eventos. |
| 39 | Escala de equipe (HR) | ✘ | Fora do escopo do GC (melhor numa planilha ou app próprio). |
| 40 | Simular projeção (HR) | ✔ | A prévia + o link da saída já cumprem. |

---

## (c) Lista priorizada do que implementar

Esforço: **P** = pequeno (horas) · **M** = médio (1–2 dias) · **G** = grande (vários dias).
Impacto pensado para **voluntário que não entende de tecnologia**.

### Prioridade 1: fazer primeiro (alto impacto, esforço pequeno)

| # | O quê | Esforço | Impacto | Por quê |
|---|---|---|---|---|
| 1 | **Avisos prontos com campos** (Chamar pessoa, Carro, Kids, Berçário) | P/M | ★★★★★ | É o que mais acontece de improviso no culto e hoje exige digitar tudo. Com campos, o voluntário só preenche o nome. |
| 2 | **Faixa fixa "Tirar" por camada** (Letra · Tarja · Mídia · Logo · Avisos) + F2–F6 + bolinha "no ar" | P | ★★★★★ | Tira o medo de "o que está no ar?". É o ponto mais forte do ProPresenter. |
| 3 | **Recado para o palco** (só no retorno, com botões prontos) | P | ★★★★ | Comunicação mídia → púlpito/banda sem levantar da mesa. |
| 4 | **Histórico + favoritos da Bíblia** | P | ★★★★ | O pregador repete passagens; com 1 clique volta. |
| 5 | **Timer: "ao zerar, ▶ próximo do roteiro"** + timers favoritos | P | ★★★★ | A contagem do pré-culto já puxa a vinheta/abertura sozinha. |
| 6 | **Gerador de link de saída com caixinhas** | P | ★★★ | Ninguém precisa decorar `&camadas=letra&fundo=verde`. |

### Prioridade 2: em seguida (médio esforço, bom ganho)

| # | O quê | Esforço | Impacto |
|---|---|---|---|
| 7 | **Duas versões da Bíblia ao mesmo tempo** | M | ★★★★ |
| 8 | **Busca por palavra na Bíblia** (AT/NT/livro) | M | ★★★★ |
| 9 | **Leitura alternada Igreja/Dirigente** | P/M | ★★★ |
| 10 | **Controle simplificado no celular** (`controle.html`): Próximo/Anterior/Tirar + modo "só Bíblia" e "só avisos" com PIN | M | ★★★★ |
| 11 | Retorno com **layouts prontos** + Tom da música + 1ª linha do próximo | M | ★★★ |
| 12 | Vídeo: "ao terminar: segurar / próximo do roteiro" + botões −10 s/+10 s | P/M | ★★★ |
| 13 | Editor de música com **prévia dos slides ao lado** + letra do atalho na miniatura | M | ★★★ |
| 14 | Botões **Tela preta** e **Só o logo** | P | ★★★ |

### Prioridade 3: depois (bom ter)

| # | O quê | Esforço | Impacto |
|---|---|---|---|
| 15 | Histórico "já foi ao ar" + **relatório de músicas tocadas** | M | ★★★ |
| 16 | Rodízio automático de avisos/imagens no pré-culto | M | ★★★ |
| 17 | Trilha de fundo (playlist de áudio com fade) | M | ★★ |
| 18 | "Limpar tudo menos o logo" (grupos de limpeza simples) | P | ★★ |
| 19 | Macros / botão "Início do culto" | G | ★★ |
| 20 | Looks (perfis de saída) | G | ★★ |

### Princípios para manter o GC fácil (tirados dos dois)
1. **Botão grande, cor fixa por tipo**: o Holyrics dá uma cor para cada grupo de livros e o ProPresenter uma para cada parte da música. No GC, que **cada camada tenha sempre a mesma cor** (ex.: letra azul, tarja laranja, aviso vermelho) em botão, prévia e bolinha "no ar".
2. **Uma tecla, uma ação, sempre a mesma**: F1 tudo, F2–F6 por camada, Enter põe no ar, Esc tira. Mostrar as teclas escritas nos botões.
3. **Modelos em vez de digitar**: avisos com campos, timers favoritos, passagens favoritas.
4. **Ver antes de pôr no ar**: o GC já tem prévia, o que é uma vantagem sobre o ProPresenter, que vai direto. Manter isso em tudo que for novo.
5. **Celular com função limitada**: quem só cuida da Bíblia vê só a Bíblia (ideia do Holyrics com senha por função).

---

## Onde o GC já é melhor
- **Tarjas** com galeria de modelos, animação e "mover na tela com safe zone": nenhum dos dois tem algo tão simples.
- **Prévia antes do ar** (o ProPresenter vai direto ao clicar).
- **Roda no navegador e sai em link** para OBS/vMix, sem instalar nada e sem licença.
- **Agendamento** de entrada/saída por item e **placar**.
- **Logos com contagem regressiva** e QR Code na tela.

---

## Anexo: versões da Bíblia no Holyrics (verificado em 13/12/2026, só olhando)

**1. Versões que aparecem no Holyrics** (Versão → Padrão, `hr-15` a `hr-17`; ✔ = já instalada e usável)
- **Português:** Almeida Corrigida Fiel (ACF, padrão) ✔ · **Almeida Revista e Atualizada (requer cadastro)** · **Almeida Revista e Corrigida (requer cadastro)** · Almeida Século 21 ✔ · BKJ Bíblia King James Fiel 1611 ✔ · King James Atualizada ✔ · **Nova Almeida Atualizada (requer cadastro)** · Nova Bíblia Viva ✔ · **Nova Tradução na Linguagem de Hoje (requer cadastro)** · Nova Versão Internacional ✔ · Nova Versão Transformadora ✔
- **English:** American King James Version, King James Version, New International Version
- **Español:** La Biblia de las Américas, Nueva Biblia de las Américas, Nueva Traducción Viviente, Nueva Versión Internacional, Reina Valera 1909
- **Outra:** (Ukrainian) Ukranian Bible, BJU 1996
- Abas abertas hoje na tela da Bíblia: ACF + NVI + A21.

**Disponíveis para baixar** (Versão → Baixar, `hr-19`, `hr-20`): é uma lista enorme de domínio público/abertas, em centenas de idiomas. Em português só aparecem **Bíblia Livre Para Todos**, **a BÍBLIA para todos (Portugal)** e **Almeida Revista e Corrigida (Portugal)**. Já baixadas (✔): American King James Version, King James Version, Reina Valera 1909.

**2. NAA (Nova Almeida Atualizada)**
- Aparece na lista principal do Holyrics, mas com a marca **"(Requer cadastro)"**. A mesma marca está na ARA, ARC e NTLH, as quatro da Sociedade Bíblica do Brasil.
- **Não está na lista de download** (filtrar "Almeida" mostra só a ARC de Portugal; "Nova" não mostra nada).
- Não cliquei para ativar, então não vi o que o cadastro pede (se é só login na conta Holyrics ou se exige plano pago). A tela não fala de assinatura nem de preço. Para saber, é preciso selecionar a NAA uma vez e ver o que ele pede (isso não muda nada no telão, mas é uma ação no programa).

**3. Exportar versão da Bíblia**
- **Não encontrei exportação de Bíblia.** O menu Versão só tem **Importar → "Zefania XML"** (`hr-18`). A lista da aba da versão (`hr-21`) tem Atalhos, Pesquisar, versões e Baixar, mas não tem Exportar.
- O único "exportar" geral é **Ferramentas → Backup → Arquivo (.hbac)** ou Google Drive (`hr-22`): é o backup do programa inteiro, não da Bíblia.
- **Para o GC:** vale aceitar **Zefania XML** na importação de versões (é o formato que o Holyrics importa e é comum para Bíblias abertas). Isso não resolve a NAA: as versões da SBB são licenciadas e só ficam dentro do Holyrics depois do cadastro.
