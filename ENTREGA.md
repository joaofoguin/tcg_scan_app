# Card Scanner TCG – material de entrega

## 1. Roteiro do vídeo (1 a 3 min)

> Dica: antes de gravar, **desinstale o app** para o pedido de permissão aparecer de novo.
> Grave a tela com o gravador nativo do Android (painel rápido → "Gravar tela").

| # | Tempo | O que fazer na tela | O que narrar (opcional) |
|---|-------|---------------------|-------------------------|
| 1 | 0:00 | Abrir o app vazio | "Esse é o Card Scanner TCG, um app para catalogar minha coleção de cartas Pokémon." |
| 2 | 0:10 | Tocar em **Nova carta** → **Fotografar minha carta** → **Câmera** | "Para cadastrar, eu fotografo a carta." |
| 3 | 0:15 | Aparece o pedido de permissão → tocar **Não permitir** | "Se eu negar a câmera..." |
| 4 | 0:20 | Mostrar a SnackBar explicando e tocar **GALERIA** (ou salvar sem foto) | "...o app explica o que aconteceu e continua funcionando: posso usar a galeria." |
| 5 | 0:35 | Tocar **Câmera** de novo → **Permitir** → fotografar uma carta real | "Agora permitindo, a câmera abre e eu fotografo a carta." |
| 6 | 0:50 | Preencher nome, número, coleção, tipo, raridade, quantidade 2 → **Salvar** | Mostrar o "Processando foto..." e o "Salvando..." |
| 7 | 1:05 | Aba **Quero** → **Nova desejada** → **Buscar no catálogo** → digitar "Charizard" → tocar numa versão → **Quero essa** | "Para a lista de desejos, eu busco a carta num catálogo online e adiciono com um toque." |
| 7b | 1:15 | *(opcional)* Ligar o modo avião e buscar de novo → mostrar "Sem conexão com a internet" | "Sem internet, o app avisa e o resto continua funcionando." |
| 8 | 1:20 | Abrir uma carta → **Compartilhar carta** → mostrar o WhatsApp com foto e texto | "O segundo recurso: compartilhar pelo menu do sistema." |
| 9 | 1:35 | Menu ↗ → **Compartilhar lista de desejos** | "Dá pra mandar a lista pra galera pedindo troca." |
| 10 | 1:45 | **Pesquisar preço na internet** → abre o navegador | "E abrir o navegador pra ver o preço." |
| 11 | 1:55 | Fechar o app pelos "recentes" (arrastar) e abrir de novo | "Fechando e abrindo o app, a coleção continua lá – está salva no SharedPreferences." |
| 12 | 2:10 | *(opcional)* Negar de novo marcando "não perguntar" → mostrar o diálogo **Câmera bloqueada** → **Abrir configurações** | "Se a câmera for bloqueada de vez, o app leva até as configurações." |

## 2. Rascunho do texto explicativo (PDF de 1–2 páginas)

> ⚠️ Revise e escreva com suas palavras – principalmente a "maior dificuldade", que tem que ser a **sua**.

**Finalidade e telas**
O Card Scanner TCG serve para catalogar uma coleção de cartas de Pokémon TCG. O usuário fotografa cada carta, registra nome, número, coleção, tipo, raridade e quantidade, e separa as cartas entre "Minha coleção" e "Quero" (lista de desejos). As cartas desejadas podem ser escolhidas num catálogo online (API pública TCGdex), já com imagem oficial, número e coleção. As listas podem ser compartilhadas para combinar trocas. O app tem quatro telas: **Coleção** (inicial, com abas, busca e resumo), **Cadastro/Edição de carta**, **Busca no catálogo** e **Detalhes da carta**.

**Recursos do celular e pacotes**
- Câmera – `image_picker` (foto da carta; galeria como alternativa) e `permission_handler` (pedido da permissão).
- Compartilhamento – `share_plus` (carta com foto, lista de desejos e cartas repetidas para troca).
- Abrir links – `url_launcher` (pesquisa do preço da carta no navegador).
- Internet – `http` (busca no catálogo TCGdex; mensagens de "Buscando cartas...", sem conexão e tempo esgotado).
- Também: `path_provider` (pasta onde as fotos são guardadas) e `shared_preferences`.

**Permissões e recusa**
No `AndroidManifest.xml` foram declaradas as permissões `CAMERA` (com `uses-feature` não obrigatório) e `INTERNET` (permissão normal, concedida sem perguntar), e as `queries` para abrir o navegador e o app de câmera. A permissão é pedida só quando o usuário toca em "Câmera".
- Se negar: aparece uma mensagem explicando que sem a câmera não dá para fotografar, com um botão para escolher a foto da galeria. A carta também pode ser salva sem foto.
- Se negar marcando "não perguntar novamente": aparece um diálogo com a opção de abrir as configurações do app ou usar a galeria.
- Compartilhar e abrir links não exigem permissão; se falharem, aparece uma mensagem de erro.

**SharedPreferences**
A lista de cartas é convertida para JSON e salva na chave `cartas_colecao`. Assim a coleção, a lista de desejos e o caminho de cada foto continuam no aparelho ao fechar e abrir o app. As fotos ficam na pasta de documentos do app (e não na pasta temporária do `image_picker`, que pode ser limpa pelo sistema).

**Maior dificuldade** *(adapte para a sua experiência real)*
Ex.: ao declarar `CAMERA` no manifest, o `image_picker` passa a exigir a permissão concedida antes de abrir a câmera, senão dá erro. A solução foi pedir a permissão com o `permission_handler` antes de abrir a câmera e tratar os casos de negado e negado permanentemente.

**Capturas de tela**: (1) tela Coleção com algumas cartas; (2) tela de Detalhes ou o compartilhamento no WhatsApp.

## 3. Como montar o .zip

Zipar só: a pasta `lib`, o `pubspec.yaml` e o `android/app/src/main/AndroidManifest.xml` (mantendo as pastas).
