# Card Scanner TCG

Aplicativo Flutter para **catalogar uma coleção de cartas de Pokémon TCG**: aponte a câmera para a carta e o app a reconhece sozinho (nome, número, coleção, tipo e raridade), mostra a imagem oficial e guarda na sua coleção — com visual inspirado em uma Pokédex e uma animação de "captura" com Pokébola.

Projeto desenvolvido como trabalho final da disciplina **Programação de Aplicativos para Dispositivos Móveis** (tema: *aplicativo com recursos do celular*).

> Projeto acadêmico, sem fins comerciais e sem vínculo com The Pokémon Company, Nintendo, Creatures ou GAME FREAK. Os dados e as imagens das cartas vêm da API pública [TCGdex](https://tcgdex.dev).

---

## Funcionalidades

- **Scan ao vivo** — a câmera aparece dentro da "tela" da Pokédex; o app lê o texto da carta a cada instante e, ao reconhecer, troca a câmera pela imagem oficial da carta.
- **Reconhecimento pelo número** (`006/165`) — funciona com cartas em qualquer idioma, inclusive treinadores e cartas *ex*, holo e full art.
- **Animação de captura** — ao confirmar que a carta é sua, uma Pokébola é arremessada, a carta é sugada, a bola balança três vezes e aparece **"Gotcha!"**.
- **Minha coleção × Quero** — coleção e lista de desejos, com quantidade de cópias (o scan soma +1 se você já tem a carta).
- **Busca no catálogo** com filtros de categoria (Pokémon, Treinador, Energia), tipo, "só ex" e ordem de lançamento.
- **Cadastro à mão** com sugestões de nome enquanto digita e preenchimento automático (imagem, coleção, tipo e raridade) a partir do nome e do número.
- **Filtros e ordenação na coleção** — por tipo, raridade, nome, número, mais recentes, quantidade ou mais raras (a ordenação fica salva).
- **Compartilhar** a carta, a lista de desejos ou as repetidas para troca (WhatsApp, e-mail...).
- **Pesquisar preço** da carta no navegador.
- Tudo salvo no aparelho: a coleção continua lá ao fechar e abrir o app, e as imagens das cartas aparecem **mesmo sem internet**.

## Telas

| Tela | O que faz |
|------|-----------|
| **Coleção** (inicial) | Abas "Minha coleção" e "Quero", resumo em visor LCD, busca, filtros e ordenação |
| **Escanear carta** | Câmera ao vivo, reconhecimento automático, Tenho/Quero e animação de captura |
| **Busca no catálogo** | Busca por nome com filtros, pré-visualização e "Já tenho"/"Quero essa" |
| **Detalhes da carta** | Imagem oficial, ficha de dados, quantidade, compartilhar, preço, mover de lista, editar e excluir |
| **Cadastro / edição à mão** | Formulário com autocompletar do nome e preenchimento automático pelo número |

## Recursos do celular e pacotes

| Recurso | Pacote | Uso no app |
|---------|--------|-----------|
| Câmera ao vivo | [`camera`](https://pub.dev/packages/camera) | Imagem da câmera dentro da tela de scan, foco por toque |
| Permissões | [`permission_handler`](https://pub.dev/packages/permission_handler) | Pede a câmera no momento do uso e trata a recusa |
| Leitura de texto (OCR) | [`google_mlkit_text_recognition`](https://pub.dev/packages/google_mlkit_text_recognition) | Lê nome, número e código da coleção, no próprio aparelho |
| Galeria | [`image_picker`](https://pub.dev/packages/image_picker) | Alternativa quando a câmera é negada |
| Processamento de imagem | [`image`](https://pub.dev/packages/image) | Recorta e amplia o rodapé; compara cores entre edições |
| Internet | [`http`](https://pub.dev/packages/http) | Catálogo de cartas TCGdex |
| Armazenamento local | [`shared_preferences`](https://pub.dev/packages/shared_preferences) | Coleção (JSON), imagens das cartas para uso offline e ordenação escolhida |
| Compartilhar | [`share_plus`](https://pub.dev/packages/share_plus) | Carta, lista de desejos e repetidas |
| Abrir links | [`url_launcher`](https://pub.dev/packages/url_launcher) | Pesquisa de preço no navegador |
| Vibração | `HapticFeedback` (Flutter) | Ao reconhecer e ao "capturar" a carta |

### Permissões (`AndroidManifest.xml`)

- `CAMERA` — pedida só ao abrir a tela de scan. Se o usuário **negar**, a tela explica o motivo e oferece "Permitir câmera" ou "Galeria"; se negar com **"não perguntar novamente"**, oferece "Abrir configurações" (e a câmera liga sozinha ao voltar). O resto do app continua funcionando.
- `INTERNET` — permissão normal (concedida sem perguntar). Sem conexão, o app avisa e a coleção salva continua disponível.

**Privacidade:** as fotos da câmera servem só para a leitura e são apagadas logo em seguida. O app guarda apenas os dados da carta e o link da imagem oficial.

## Como o reconhecimento funciona

```mermaid
flowchart TD
    A[Quadro da câmera] --> B[ML Kit lê o texto]
    B --> C{Achou o número<br/>006/165?}
    C -- não --> D[Recorta o rodapé, aumenta<br/>o contraste e amplia até 3x]
    D --> B2[ML Kit lê de novo] --> C2{Achou?}
    C2 -- não, mas leu o nome --> N[Busca pelo nome e escolhe a<br/>edição comparando as cores]
    C -- sim --> E[Coleções com 165 cartas<br/>→ carta nº 6 de cada uma]
    C2 -- sim --> E
    E --> F{Mais de uma<br/>coleção?}
    F -- sim --> G[Desempate: código da coleção no rodapé<br/>→ nome → cores da foto → mais recente]
    F -- não --> H
    G --> H[Confirmação: nome confere<br/>ou mesmo número em 2 quadros]
    N --> I
    H --> I[Mostra a imagem oficial<br/>Tenho / Quero]
```

Detalhes que fazem diferença:

- O **número + total da coleção** é igual em cartas de qualquer idioma, então cartas em português são reconhecidas mesmo com o catálogo em inglês.
- O OCR troca letras parecidas; o app corrige `O→0` e `l→1` no número, entende o logo estilizado "ex" lido como `eX`, `@X` ou `CX`, e ignora cabeçalhos como "Evolui de...", "TRAINER", "Item" (ou "Jtem").
- Quando duas coleções têm o mesmo total (ex.: *Scarlet & Violet* e *Chilling Reign* têm 198 cartas), o **código da coleção** impresso ao lado do número (`SVI`, `PAL`, `MEG`...) decide — mesmo lido com erros, como `SYn` ou `GSVin`.
- Para separar edições de uma mesma carta (normal, full art, ilustração especial), o app compara um **histograma de cores** da foto com o de cada imagem oficial, aceitando só quando a diferença é clara.

## Estrutura do projeto

```
lib/
├── main.dart                       # App e tema
├── models/
│   ├── carta.dart                  # Carta da coleção (JSON ↔ objeto)
│   └── carta_catalogo.dart         # Resultado da busca no catálogo
├── screens/
│   ├── colecao_screen.dart         # Tela inicial: coleção, desejos, filtros
│   ├── scan_carta_screen.dart      # Câmera ao vivo e reconhecimento
│   ├── busca_catalogo_screen.dart  # Busca com filtros
│   ├── detalhes_carta_screen.dart  # Ficha da carta
│   └── cadastro_carta_screen.dart  # Cadastro/edição com autocompletar
├── services/
│   ├── camera_service.dart         # Permissão da câmera e galeria
│   ├── reconhecimento_service.dart # ML Kit + interpretação do texto lido
│   ├── catalogo_service.dart       # API TCGdex e identificação da carta
│   ├── comparador_imagem.dart      # Recorte da carta e assinatura de cor
│   ├── armazenamento_service.dart  # SharedPreferences (coleção e ordenação)
│   ├── imagem_offline_service.dart # Imagens das cartas salvas para offline
│   └── compartilhar_service.dart   # Compartilhar e abrir links
├── theme/pokedex_tema.dart         # Cores e tema estilo Pokédex
├── utils/tipos_carta.dart          # Tipos, raridades, traduções e cores
└── widgets/
    ├── pokedex_widgets.dart        # Lente, LEDs, tela, visor LCD, linha de scan
    ├── captura_pokebola.dart       # Animação de captura com "Gotcha!"
    ├── carta_tile.dart             # Ficha da carta na grade
    └── foto_carta.dart             # Imagem oficial com carregamento
test/                               # Testes de interpretação do OCR e de cor
```

## Como rodar

**Requisitos:** Flutter 3.x (testado com 3.47) e Android SDK. O scan precisa de um aparelho ou emulador **Android** (o ML Kit não roda na versão web).

```bash
flutter pub get
flutter run
```

Testes automáticos:

```bash
flutter test
```

### Dicas

- **Celular de verdade** dá o melhor resultado: ative a *Depuração USB* e conecte pelo cabo.
- **Emulador com webcam/celular como câmera:** o seletor do Android Studio só oferece a webcam do notebook. Para usar outra câmera (ex.: o app *Iriun*), abra o emulador pela linha de comando:
  ```bash
  emulator -avd NOME_DO_AVD -camera-back webcam1 -camera-front webcam0
  ```
  (`emulator -webcam-list` mostra as câmeras disponíveis.)
- **Flutter instalado em uma pasta com espaço** (ex.: `C:\Program Files\flutter`) quebra o build com o erro *"'C:\Program' não é reconhecido"*. Use o caminho curto do Windows no PATH: `C:\PROGRA~1\flutter\bin`.
- Para escanear melhor: carta ocupando a moldura, boa luz, sem reflexo no número (incline uns 15°) e toque no número para focar.

## Limitações conhecidas

- O catálogo usa os **nomes em inglês**; busca e sugestões por nome em português não funcionam (o scan, que usa o número, funciona).
- Cartas promocionais sem o formato `000/000` dependem da leitura do nome.
- Cartas reimpressas com a mesma arte em coleções diferentes podem precisar do botão "Não é essa? Escanear de novo".
- A API pública pode limitar muitas requisições seguidas.

## Créditos

- Dados e imagens das cartas: [TCGdex](https://tcgdex.dev) (API aberta).
- Reconhecimento de texto: [Google ML Kit](https://developers.google.com/ml-kit/vision/text-recognition/v2).
- Pokémon e Pokémon TCG são marcas de The Pokémon Company, Nintendo, Creatures e GAME FREAK. Este é um projeto de estudo sem fins comerciais.
