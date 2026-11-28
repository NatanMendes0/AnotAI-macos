# Design do AnotAI para macOS

O AnotAI captura reuniões no Mac e reúne anotações, transcrição e ata em uma biblioteca escolhida pela pessoa. A interface dá espaço para escrever durante a conversa e consultar as decisões depois.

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

Arraste o divisor entre notas e painel lateral para ajustar a largura de **Transcrição** e **Perguntar à IA**. As duas abas compartilham essa largura. No chat, o histórico ocupa o espaço disponível e o campo de pergunta fica no rodapé do painel.

## Primeira gravação

| Momento | O que a interface precisa responder |
|---|---|
| Configuração | O microfone alimenta **Eu**. O som reproduzido pelo Mac alimenta **Outros**. Explique a permissão do sistema pelo nome usado no macOS e indique que a IA para gerar atas é opcional. |
| Antes de gravar | Mostre as fontes configuradas, se a transcrição roda neste Mac ou na nuvem e a pasta de destino. Sinalize se uma permissão ou a configuração do transcritor estiver pendente. |
| Gravando | Mantenha estado, duração, medidores e controles de pausa e parada legíveis. Os avisos de captura e processamento aparecem junto da gravação. |
| Primeira ata | Dê espaço para Resumo, Decisões e Próximos passos. Mantenha o menu **Exportar** junto às abas das notas e abra o painel lateral na aba **Transcrição**, com origem e horário por trecho. A aba **Perguntar à IA** fica ao lado. |

Em transcrição, **Eu** e **Outros** identificam canais de áudio. Cada trecho recebe o seu próprio timestamp. Se o reconhecimento de fala falhar ou estiver pendente, mostre o estado e a ação disponível. Indique o provedor quando houver processamento na nuvem.

O protótipo usa uma reunião fictícia e simula o caminho da configuração à ata. O teste de UX é pedir que a pessoa explique quais fontes serão capturadas, onde o áudio será processado e onde os arquivos serão salvos antes de gravar. Na ata, peça que localize o trecho que embasou uma decisão.

## Referências da pesquisa

- Avaliações do Granola destacam notas organizadas e gravação sem bot. Há relatos de atribuição imprecisa de falas. A direção para o AnotAI é descrever a origem do áudio com os rótulos **Eu** e **Outros**. [Granola no G2](https://www.g2.com/products/granola/reviews)
- Avaliações do Tactiq valorizam decisões e próximos passos fáceis de localizar e relatam falhas pontuais de transcrição. Isso fundamenta manter a ata concisa com a transcrição e os horários ao alcance. [Tactiq no G2](https://www.g2.com/products/tactiq/reviews)

## Ícone

A onda branca termina em azul `#164194` sobre fundo preto. A forma veio dos conceitos criados com Icon Design e ImageGen e foi redesenhada em vetor. [Favicon SVG](Support/favicon.svg) · [Fonte do ícone macOS](Support/AppIcon.svg) · [Ícone empacotado](Support/AppIcon.icns)

Use `make icon` para regenerar o ICNS após alterações no SVG do macOS. Ao revisar a marca, confira sua silhueta a 16 e 32 px sobre fundos claros e escuros.
