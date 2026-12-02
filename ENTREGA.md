# Card Scanner TCG – material de entrega

## 1. Roteiro do vídeo (1 a 3 min)

> Dica: antes de gravar, **desinstale o app** para o pedido de permissão aparecer de novo.
> Grave a tela com o gravador nativo do Android (painel rápido → "Gravar tela").

| # | Tempo | O que fazer na tela | O que narrar (opcional) |
|---|-------|---------------------|-------------------------|
| 1 | 0:00 | Abrir o app vazio | "Esse é o Card Scanner TCG, um app para catalogar minha coleção de cartas Pokémon." |
| 2 | 0:10 | Tocar em **Nova carta** → **Escanear minha carta** | "Para cadastrar, eu escaneio a carta com a câmera." |
| 3 | 0:15 | Aparece o pedido de permissão → tocar **Não permitir** | "Se eu negar a câmera..." |
| 4 | 0:20 | Mostrar o aviso "Sem permissão da câmera" com os botões **Permitir câmera** e **Galeria** | "...o app explica o que aconteceu e continua funcionando: dá pra usar uma imagem da galeria." |
| 5 | 0:35 | Tocar **Permitir câmera** → **Permitir** → a câmera aparece dentro da tela da Pokédex | "Agora permitindo, a câmera abre aqui dentro do app." |
| 6 | 0:45 | Apontar para uma carta real: linha de scan → visor "Li 006/165. Buscando no catálogo..." → a câmera vira a **imagem oficial** com o selo RECONHECIDA → **Tenho** → animação da **Pokébola capturando a carta** e "Gotcha!" | "O app lê o nome e o número impressos na carta, acha ela no catálogo e mostra a imagem oficial. A foto não é guardada." |
| 7 | 1:05 | Escanear a mesma carta de novo → **Tenho** → "agora são 2" | "Se eu já tenho, ele soma mais uma cópia." |
| 8 | 1:15 | Aba **Quero** → **Nova desejada** → **Buscar no catálogo** → filtro de tipo **Fogo** → "Charizard" → **Quero essa** | "Para a lista de desejos, eu busco a carta no catálogo online, com filtros." |
| 8a | 1:25 | **Cadastrar à mão** → digitar "chariz" → escolher na lista de sugestões → número "006/165" → a carta aparece e os campos se preenchem | "À mão também: o app sugere o nome e acha a carta pelo número." |
| 8c | 1:35 | Na coleção, botão de **filtros** → ordenar por "Mais raras" / filtrar por tipo | "A ordenação escolhida também fica salva." |
| 8b | 1:25 | *(opcional)* Modo avião e buscar de novo → "Sem conexão com a internet" | "Sem internet, o app avisa e o resto continua funcionando." |
| 9 | 1:30 | Abrir uma carta → **Compartilhar carta** → WhatsApp com o texto e o link da imagem | "Compartilhar pelo menu do sistema." |
| 10 | 1:40 | Menu ↗ → **Compartilhar lista de desejos** | "Dá pra mandar a lista pra galera pedindo troca." |
| 11 | 1:50 | **Pesquisar preço na internet** → abre o navegador | "E abrir o navegador pra ver o preço." |
| 12 | 2:00 | Fechar o app pelos "recentes" (arrastar) e abrir de novo | "Fechando e abrindo o app, a coleção continua lá – está salva no SharedPreferences." |
| 13 | 2:15 | *(opcional)* Negar de novo marcando "não perguntar" → **Abrir configurações** | "Se a câmera for bloqueada de vez, o app leva até as configurações." |

## 2. Rascunho do texto explicativo (PDF de 1–2 páginas)

> ⚠️ Revise e escreva com suas palavras – principalmente a "maior dificuldade", que tem que ser a **sua**.

**Finalidade e telas**
O Card Scanner TCG serve para catalogar uma coleção de cartas de Pokémon TCG. O usuário aponta a câmera para a carta e o app a reconhece sozinho (nome, número, coleção, tipo e raridade), mostrando a imagem oficial dela. As cartas ficam separadas entre "Minha coleção" e "Quero" (lista de desejos), e as listas podem ser compartilhadas para combinar trocas. O app tem cinco telas: **Coleção** (inicial, com abas, busca, filtros por tipo/raridade, ordenação e resumo), **Escanear carta** (câmera ao vivo), **Busca no catálogo** (com filtros de categoria, tipo, "só ex" e ordem), **Detalhes da carta** e **Cadastro/edição à mão** (com sugestões de nome e preenchimento automático pelo número). Ao confirmar que tem a carta, uma animação mostra a Pokébola "capturando" a carta, com "Gotcha!".

**Recursos do celular e pacotes**
- Câmera – `camera` (imagem da câmera ao vivo dentro da tela de scan) e `permission_handler` (pedido da permissão no momento do uso). A galeria (`image_picker`) é a alternativa quando a câmera é negada.
- Reconhecimento de texto – `google_mlkit_text_recognition` (ML Kit, roda no aparelho, sem internet): a cada instante o app tira um quadro da câmera, lê o nome e o número "006/165" e apaga o quadro em seguida.
- Internet – `http`: com o número lido, o app acha a carta no catálogo público TCGdex (coleções com 165 cartas → carta nº 6) e baixa os dados e a imagem oficial. Também usado na busca por nome.
- Compartilhamento – `share_plus` (carta, lista de desejos e cartas repetidas para troca).
- Abrir links – `url_launcher` (pesquisa do preço da carta no navegador).
- Vibração – `HapticFeedback` do próprio Flutter, quando a carta é reconhecida.

**Permissões e recusa**
No `AndroidManifest.xml` foram declaradas as permissões `CAMERA` (com `uses-feature` não obrigatório) e `INTERNET` (permissão normal, concedida sem perguntar), e as `queries` para abrir o navegador. A câmera é pedida só quando o usuário abre a tela de scan.
- Se negar: a tela mostra "Sem permissão da câmera" e oferece "Permitir câmera" (pede de novo) ou "Galeria" (reconhece a carta a partir de uma imagem). O resto do app continua funcionando.
- Se negar marcando "não perguntar novamente": o botão vira "Abrir configurações"; ao voltar do app de configurações, a câmera liga sozinha.
- Sem internet: o scan avisa "Sem conexão com a internet" e tenta de novo; a coleção salva continua disponível.

**SharedPreferences**
A lista de cartas é convertida para JSON e salva na chave `cartas_colecao` (nome, número, coleção, tipo, raridade, quantidade, lista e o link da imagem oficial). Assim a coleção e a lista de desejos continuam no aparelho ao fechar e abrir o app. A ordenação escolhida na coleção também fica salva (chave `ordem_da_colecao`), e a imagem oficial de cada carta é guardada em base64 (chave `imagem_offline:<link>`) para aparecer sem internet. As fotos da câmera não são guardadas: servem só para a leitura e são apagadas logo depois – a imagem exibida é a oficial do catálogo.

**Maior dificuldade** *(adapte para a sua experiência real)*
Ex.: fazer o leitor de texto achar o número da carta, que é muito pequeno (principalmente em cartas ex, sobre fundo brilhante). A solução foi usar a maior resolução da câmera, recortar e ampliar o rodapé com mais contraste, procurar o padrão "000/000", corrigir letras confundidas (O→0, l→1) e identificar a carta pelo número + total da coleção, que é igual em cartas de qualquer idioma. Quando duas coleções têm o mesmo total (ex.: 198 cartas), o app desempata pelo código da coleção impresso no rodapé ("PAL", "SVI"), pelo nome ou comparando as cores da foto com a imagem oficial.

**Capturas de tela**: (1) tela de scan com a carta reconhecida; (2) tela Coleção com algumas cartas.

## 3. Como montar o .zip

Zipar só: a pasta `lib`, o `pubspec.yaml` e o `android/app/src/main/AndroidManifest.xml` (mantendo as pastas).
