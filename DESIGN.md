# Design do AnotAI para macOS

O AnotAI captura reuniões no Mac e reúne anotações, transcrição e Resumo por IA em uma biblioteca escolhida pela pessoa. A interface dá espaço para escrever durante a conversa e consultar as decisões depois. O resumo prioriza assuntos discutidos, decisões e próximos passos.

## Identidade visual

O tema claro é o padrão. A interface usa SF Pro e SF Symbols com a hierarquia visual do macOS. O tema escuro adapta o contraste de texto, ações e seleção para superfícies escuras.

| Papel | Claro | Escuro |
|---|---|---|
| Texto principal | `#000000` | `#FFFFFF` |
| Superfície de leitura | `#FFFFFF` | `#171717` |
| Fundo entre painéis | `#F2F3F5` | `#101010` |
| Barra lateral e controles agrupados | `#F6F6F6` | `#1E1E1E` |
| Texto secundário | `#555555` | `#B5B5B5` |
| Ação principal | `#000000` com texto branco | `#FFFFFF` com texto preto |
| Azul da marca | `#164194` | `#164194` |
| Azul para texto e ícones | `#164194` | `#ABC5FF` |
| Fundo de seleção | `#EEF3FC` | `#1B2A48` |
| Divisores | `#E4E4E4` | `#333333` |

Os tokens ficam em [CoastalTheme.swift](Sources/AnotAI/UI/CoastalTheme.swift). Use o azul em seleção, ícones de contexto e links. Vermelho indica gravação ativa, parada ou erro. Verde e âmbar sinalizam sucesso e aviso, acompanhados de texto ou símbolo. Mantenha contraste de pelo menos 4,5:1 no texto de interface em tamanho normal.

O título de reunião usa 22 pt semibold e o título da tela inicial usa 30 pt semibold no app. Controles usam 12–14 pt e metadados usam 11–12 pt. Use dígitos monoespaçados para duração e timestamps. Prefira separadores finos, cantos de 7–10 pt em controles e mais espaço ao redor de seções do que entre itens relacionados.

A janela principal usa painéis com cantos de 16 pt, margem externa de 14 pt e intervalos de 12 pt entre blocos. A biblioteca, o cabeçalho da reunião, as notas e o painel lateral têm superfícies próprias. O cabeçalho traz a assinatura **Feito por Natan Mendes 🤖** no canto superior direito, acima dos botões da reunião.

Os seletores do cabeçalho exibem os títulos **Categoria** e **Template do Resumo** acima dos campos. As abas usam **Notas**, **Resumo por IA** e **Prompt para Resumo por IA**, com quebra em duas linhas quando o painel estiver estreito.

O nome **AnotAI** no topo da barra lateral abre a tela inicial e limpa a busca. A criação de reuniões fica no botão **+ Nova reunião**; o menu **⋯** ao lado lista diretamente as categorias na seção **Gravar em categoria**. A tela inicial apresenta os detalhes de captura, transcrição e armazenamento. Os menus dos cabeçalhos das categorias incluem **gravar aqui** e os controles de organização.

Arraste o divisor entre notas e painel lateral para ajustar a largura de **Transcrição** e **Perguntar à IA**. As duas abas compartilham essa largura. No chat, o histórico ocupa o espaço disponível e o campo de pergunta fica no rodapé do painel.

As trocas de reunião e de aba usam fades de 170 ms. O painel lateral abre e recolhe em 260 ms e recupera a largura ajustada. O divisor acompanha o arraste diretamente e aceita ajuste pelas setas quando está em foco. Com **Reduzir Movimento** ativado no macOS, essas mudanças acontecem imediatamente.

Durante a gravação, um controle flutuante de 232 × 44 pt aparece sobre as outras janelas, inclusive em outros Spaces. Os três botões usam apenas os ícones de pausa ou retomada, parada e anotações rápidas, com nomes acessíveis e dicas ao passar o cursor. A alça de pontos permite arrastar o pin, cuja posição é lembrada. O pop-up de notas aceita texto sem trazer a janela principal para a frente, é redimensionável e compartilha o texto com o editor da reunião. Parar a gravação salva as notas e recolhe os dois painéis. A opção fica em **Configurações → Gravação**.

A barra de gravação mostra visualizadores independentes de **Microfone** e **Computador**, com hastes verticais finas, centradas e azuis. O histórico usa os níveis reais de cada fonte, atualizado a cada 100 ms. Na pausa ou sem sinal, as hastes voltam à altura mínima; uma fonte desativada fica esmaecida. O pin usa duas versões compactas com os ícones de microfone e alto-falante. As transições respeitam **Reduzir Movimento**. Em janelas estreitas, os medidores e o estado da transcrição passam para uma segunda linha.

Os botões da interface respondem à passagem do cursor e à pressão com mudanças discretas de opacidade. O botão volta suavemente ao tamanho normal ao soltar. Com **Reduzir Movimento**, a resposta de opacidade é imediata e o tamanho permanece fixo. Menus e controles do sistema usam o comportamento do macOS.

Quando o Resumo por IA fica pronto, a área de leitura aparece em 300 ms com um fade e um deslocamento curto para cima. A opção **Reduzir Movimento** exibe o resumo imediatamente.

Em **Configurações**, a seleção da lateral e a entrada de cada seção usam um fade curto. Cada seção abre no topo. O conteúdo de chaves e tokens é ocultado imediatamente, enquanto o rótulo ou ícone do botão acompanha a mudança com uma transição discreta.

## Primeira gravação

| Momento | O que a interface precisa responder |
|---|---|
| Configuração | O microfone alimenta **Eu**. O som reproduzido pelo Mac alimenta **Outros**. Explique a permissão do sistema pelo nome usado no macOS e indique que a IA para gerar o Resumo por IA é opcional. |
| Antes de gravar | Mostre as fontes configuradas, se a transcrição roda neste Mac ou na nuvem e a pasta de destino. Sinalize se uma permissão ou a configuração do transcritor estiver pendente. |
| Gravando | Mantenha estado, duração, medidores e controles de pausa e parada legíveis. Os avisos de captura e processamento aparecem junto da gravação. |
| Primeiro Resumo por IA | Dê espaço para Resumo, Decisões e Próximos passos. Mantenha o menu **Exportar** junto às abas das notas e abra o painel lateral na aba **Transcrição**, com origem e horário por trecho. A aba **Perguntar à IA** fica ao lado. |

Em transcrição, **Eu** e **Outros** identificam canais de áudio. Cada trecho recebe o seu próprio timestamp. Se o reconhecimento de fala falhar ou estiver pendente, mostre o estado e a ação disponível. Indique o provedor quando houver processamento na nuvem.

O protótipo usa uma reunião fictícia e simula o caminho da configuração ao Resumo por IA. O teste de UX é pedir que a pessoa explique quais fontes serão capturadas, onde o áudio será processado e onde os arquivos serão salvos antes de gravar. No resumo, peça que localize o trecho que embasou uma decisão.

## Referências da pesquisa

- Avaliações do Granola destacam notas organizadas e gravação sem bot. Há relatos de atribuição imprecisa de falas. A direção para o AnotAI é descrever a origem do áudio com os rótulos **Eu** e **Outros**. [Granola no G2](https://www.g2.com/products/granola/reviews)
- Avaliações do Tactiq valorizam decisões e próximos passos fáceis de localizar e relatam falhas pontuais de transcrição. Isso fundamenta manter o Resumo por IA conciso com a transcrição e os horários ao alcance. [Tactiq no G2](https://www.g2.com/products/tactiq/reviews)

## Ícone

O ícone mostra duas notas sobrepostas, com linhas e uma marca de conclusão, sobre azul da marca `#164194`. A arte raster foi gerada com Icon Design e ImageGen após comparar três direções em 16, 32 e 64 px. O mesmo recurso aparece no Dock/Finder, junto ao nome AnotAI na barra lateral e na tela inicial.

[Conceitos e prompts](Support/IconExploration/prompts.txt) · [Comparação](Support/IconExploration/comparison.png) · [Documento nativo](Support/IconExploration/AnotAI.icon) · [Exportação revisada](Support/AppIcon.png) · [Ícone empacotado](Support/AppIcon.icns)

O documento do Icon Composer contém uma camada raster achatada, com os efeitos de vidro da camada desativados. As notas internas não são camadas editáveis independentes. O PNG foi exportado pela interface em **macOS pre-Tahoe**, com a máscara e a margem nativas. Use `make icon` para regenerar o ICNS desse PNG; não acrescente outra máscara ou margem. O ICNS é estático e não contém variantes dinâmicas de aparência. O custo não foi informado pela ferramenta de geração.

## Assistente geral

O histórico fica em uma lateral própria quando há espaço e em um popover nas janelas menores. Cada conversa mantém mensagens, título e rascunho. **Nova conversa** usa `⇧⌘N`; `⌘N` continua criando uma reunião. A área de leitura limita a largura do texto, mantém o campo de mensagem no rodapé e posiciona respostas longas pelo início. Tabelas e blocos de código têm rolagem horizontal própria. Detalhes das ferramentas ficam recolhidos abaixo da resposta.
