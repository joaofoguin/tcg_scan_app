import 'dart:async';

import 'package:flutter/material.dart';

import '../models/carta.dart';
import '../services/armazenamento_service.dart';
import '../services/catalogo_service.dart';
import '../theme/pokedex_tema.dart';
import '../utils/tipos_carta.dart';
import '../widgets/foto_carta.dart';
import '../widgets/pokedex_widgets.dart';

/// Tela para cadastrar uma carta à mão ou editar uma existente.
/// (Para cadastrar pela câmera, o app usa a tela de scan.)
///
/// Ajudas do catálogo enquanto o usuário digita:
/// - ao escrever o nome, aparece uma lista de sugestões (autocompletar);
/// - com o nome e o número preenchidos, o app acha a carta e preenche
///   coleção, tipo e raridade, mostrando a imagem oficial.
class CadastroCartaScreen extends StatefulWidget {
  final Carta? cartaExistente;
  final StatusCarta statusInicial;

  const CadastroCartaScreen({
    super.key,
    this.cartaExistente,
    this.statusInicial = StatusCarta.tenho,
  });

  @override
  State<CadastroCartaScreen> createState() => _CadastroCartaScreenState();
}

class _CadastroCartaScreenState extends State<CadastroCartaScreen> {
  final _formKey = GlobalKey<FormState>();
  final ArmazenamentoService _armazenamento = ArmazenamentoService();
  final CatalogoService _catalogo = CatalogoService();

  late final TextEditingController _nomeController;
  late final TextEditingController _numeroController;
  late final TextEditingController _colecaoController;
  final FocusNode _focoNome = FocusNode();
  final FocusNode _focoNumero = FocusNode();
  late String _tipo;
  late String _raridade;
  late int _quantidade;
  late StatusCarta _status;
  String? _imagemUrl; // imagem oficial da carta encontrada no catálogo
  String? _catalogoId;

  bool _salvando = false;

  // Autocompletar do nome.
  List<String> _sugestoes = [];
  bool _buscandoSugestoes = false;
  bool _mostrarSugestoes = false;
  Timer? _esperaSugestoes;

  // Busca da carta pelo nome + número.
  bool _buscandoCarta = false;
  String? _aviso; // resultado da busca, mostrado sob a imagem
  bool _cartaEncontrada = false;
  Timer? _esperaBusca;
  String? _ultimaConsulta;

  bool get _editando => widget.cartaExistente != null;

  @override
  void initState() {
    super.initState();
    // Preenche o formulário com os dados da carta quando for edição.
    final carta = widget.cartaExistente;
    _nomeController = TextEditingController(text: carta?.nome ?? '');
    _numeroController = TextEditingController(text: carta?.numero ?? '');
    _colecaoController = TextEditingController(text: carta?.colecao ?? '');
    _tipo = carta?.tipo ?? tiposDeCarta.first;
    _raridade = carta?.raridade ?? raridades.first;
    _quantidade = carta?.quantidade ?? 1;
    _status = carta?.status ?? widget.statusInicial;
    _imagemUrl = carta?.imagemUrl;
    _catalogoId = carta?.catalogoId;

    // Esconde as sugestões quando o campo do nome perde o foco (com uma
    // pequena espera, para o toque numa sugestão ainda ser recebido).
    _focoNome.addListener(() {
      if (!_focoNome.hasFocus) {
        Future<void>.delayed(const Duration(milliseconds: 200), () {
          if (mounted) setState(() => _mostrarSugestoes = false);
        });
      }
    });
  }

  @override
  void dispose() {
    _esperaSugestoes?.cancel();
    _esperaBusca?.cancel();
    _nomeController.dispose();
    _numeroController.dispose();
    _colecaoController.dispose();
    _focoNome.dispose();
    _focoNumero.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------
  // Autocompletar do nome
  // ---------------------------------------------------------------------

  /// Chamado a cada letra digitada no nome. Espera o usuário parar de
  /// digitar (400 ms) antes de consultar o catálogo, para não fazer uma
  /// busca por letra.
  void _nomeMudou(String texto) {
    _esperaSugestoes?.cancel();
    final termo = texto.trim();
    if (termo.length < 2) {
      setState(() {
        _sugestoes = [];
        _mostrarSugestoes = false;
      });
    } else {
      setState(() {
        _mostrarSugestoes = true;
        _buscandoSugestoes = true;
      });
      _esperaSugestoes = Timer(
        const Duration(milliseconds: 400),
        () => _buscarSugestoes(termo),
      );
    }
    _agendarBuscaDaCarta();
  }

  Future<void> _buscarSugestoes(String termo) async {
    try {
      final resultados = await _catalogo.buscarPorNome(termo);
      if (!mounted || _nomeController.text.trim() != termo) return;

      // Nomes sem repetição; primeiro os que começam com o que foi digitado.
      final vistos = <String>{};
      final nomes = <String>[];
      for (final carta in resultados) {
        if (vistos.add(carta.nome.toLowerCase())) nomes.add(carta.nome);
      }
      final inicio = termo.toLowerCase();
      nomes.sort((a, b) {
        final aComeca = a.toLowerCase().startsWith(inicio) ? 0 : 1;
        final bComeca = b.toLowerCase().startsWith(inicio) ? 0 : 1;
        if (aComeca != bComeca) return aComeca.compareTo(bComeca);
        return a.length.compareTo(b.length);
      });

      setState(() {
        _sugestoes = nomes.take(8).toList();
        _buscandoSugestoes = false;
      });
    } catch (e) {
      // Sem internet: simplesmente não mostra sugestões.
      if (mounted) {
        setState(() {
          _sugestoes = [];
          _buscandoSugestoes = false;
        });
      }
    }
  }

  void _escolherSugestao(String nome) {
    _nomeController.text = nome;
    setState(() {
      _mostrarSugestoes = false;
      _sugestoes = [];
    });
    // Próximo passo natural: digitar o número.
    _focoNumero.requestFocus();
    _agendarBuscaDaCarta(imediato: true);
  }

  // ---------------------------------------------------------------------
  // Busca da carta pelo nome + número
  // ---------------------------------------------------------------------

  void _agendarBuscaDaCarta({bool imediato = false}) {
    _esperaBusca?.cancel();
    _esperaBusca = Timer(
      Duration(milliseconds: imediato ? 0 : 700),
      _buscarCarta,
    );
  }

  /// Com nome e número preenchidos, procura a carta no catálogo e completa
  /// o resto do formulário (coleção, tipo, raridade e imagem oficial).
  Future<void> _buscarCarta() async {
    final nome = _nomeController.text.trim();
    // Aceita "25", "025" ou "025/165" (com o total acha a coleção certa).
    final numero = RegExp(r'^\s*([A-Za-z]*\d+)\s*(?:/\s*([A-Za-z]*\d+))?')
        .firstMatch(_numeroController.text);
    if (nome.length < 3 || numero == null) return;

    final local = numero.group(1)!;
    final total = numero.group(2);
    final consulta = '${nome.toLowerCase()}|$local|$total';
    if (consulta == _ultimaConsulta) return;
    _ultimaConsulta = consulta;

    setState(() {
      _buscandoCarta = true;
      _aviso = 'Procurando a carta no catálogo...';
    });

    try {
      final carta = await _catalogo.identificarCarta(
        nome: nome,
        numeroLocal: local,
        totalColecao: total,
        status: _status,
      );
      if (!mounted || consulta != _ultimaConsulta) return;

      if (carta == null) {
        setState(() {
          _cartaEncontrada = false;
          _imagemUrl = null;
          _catalogoId = null;
          _aviso = 'Não encontrei essa carta no catálogo. Confira o nome '
              '(em inglês) e o número, ou preencha o resto à mão.';
        });
        return;
      }

      // Achou: preenche tudo com os dados oficiais.
      setState(() {
        _cartaEncontrada = true;
        _nomeController.text = carta.nome;
        _numeroController.text = carta.numero;
        _colecaoController.text = carta.colecao;
        _tipo = carta.tipo;
        _raridade = carta.raridade;
        _imagemUrl = carta.imagemUrl;
        _catalogoId = carta.catalogoId;
        _aviso = 'Carta encontrada: ${carta.descricaoCurta}';
      });
    } on CatalogoException catch (e) {
      if (mounted) setState(() => _aviso = e.mensagem);
    } catch (e) {
      if (mounted) setState(() => _aviso = 'Não foi possível buscar a carta.');
    } finally {
      if (mounted) setState(() => _buscandoCarta = false);
    }
  }

  // ---------------------------------------------------------------------
  // Salvar
  // ---------------------------------------------------------------------

  Future<void> _salvar() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _salvando = true);

    final original = widget.cartaExistente;
    final carta = Carta(
      id: original?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      nome: _nomeController.text.trim(),
      numero: _numeroController.text.trim(),
      colecao: _colecaoController.text.trim(),
      tipo: _tipo,
      raridade: _raridade,
      quantidade: _quantidade,
      status: _status,
      // Imagem oficial: da carta encontrada aqui ou do scan/busca.
      imagemUrl: _imagemUrl,
      catalogoId: _catalogoId,
      criadaEm: original?.criadaEm ?? DateTime.now(),
    );

    try {
      await _armazenamento.salvarCarta(carta);
      if (!mounted) return;
      _mostrarMensagem(_editando ? 'Carta atualizada!' : 'Carta salva!');
      Navigator.pop(context, carta);
    } catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      _mostrarMensagem('Não foi possível salvar a carta. Tente novamente.');
    }
  }

  void _mostrarMensagem(String texto) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  // ---------------------------------------------------------------------
  // Interface
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: PokedexAppBar(
        titulo: _editando ? 'Editar carta' : 'Cadastrar à mão',
        compacta: true,
        carregando: _salvando || _buscandoCarta,
      ),
      body: PainelPokedex(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _construirImagem(),
              if (_aviso != null) ...[
                const SizedBox(height: 10),
                VisorLcd(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: Row(
                    children: [
                      Icon(
                        _buscandoCarta
                            ? Icons.travel_explore
                            : (_cartaEncontrada
                                ? Icons.check_circle
                                : Icons.info_outline),
                        size: 18,
                        color: CoresPokedex.textoLcd,
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(_aviso!)),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              SegmentedButton<StatusCarta>(
                segments: const [
                  ButtonSegment(
                    value: StatusCarta.tenho,
                    label: Text('Tenho'),
                    icon: Icon(Icons.check_circle_outline),
                  ),
                  ButtonSegment(
                    value: StatusCarta.quero,
                    label: Text('Quero'),
                    icon: Icon(Icons.favorite_border),
                  ),
                ],
                selected: {_status},
                onSelectionChanged: (selecao) =>
                    setState(() => _status = selecao.first),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _nomeController,
                focusNode: _focoNome,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Nome da carta *',
                  hintText: 'Ex.: Pikachu ex',
                  helperText: 'Sugestões do catálogo (nomes em inglês)',
                  prefixIcon: Icon(Icons.catching_pokemon),
                  border: OutlineInputBorder(),
                ),
                onChanged: _nomeMudou,
                validator: (valor) => (valor == null || valor.trim().isEmpty)
                    ? 'Informe o nome da carta'
                    : null,
              ),
              if (_mostrarSugestoes) _construirSugestoes(),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _numeroController,
                      focusNode: _focoNumero,
                      decoration: const InputDecoration(
                        labelText: 'Número',
                        hintText: '025/165',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => _agendarBuscaDaCarta(),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _colecaoController,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Coleção',
                        hintText: 'Ex.: 151',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                // A chave recria o campo quando a busca muda o tipo.
                key: ValueKey('tipo_$_tipo'),
                initialValue: _tipo,
                decoration: const InputDecoration(
                  labelText: 'Tipo',
                  border: OutlineInputBorder(),
                ),
                items: tiposDeCarta
                    .map((tipo) => DropdownMenuItem(
                          value: tipo,
                          child: Row(
                            children: [
                              Icon(iconeDoTipo(tipo),
                                  color: corDoTipo(tipo), size: 20),
                              const SizedBox(width: 8),
                              Text(tipo),
                            ],
                          ),
                        ))
                    .toList(),
                onChanged: (valor) => setState(() => _tipo = valor ?? _tipo),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey('raridade_$_raridade'),
                initialValue: _raridade,
                decoration: const InputDecoration(
                  labelText: 'Raridade',
                  border: OutlineInputBorder(),
                ),
                items: raridades
                    .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                    .toList(),
                onChanged: (valor) =>
                    setState(() => _raridade = valor ?? _raridade),
              ),
              const SizedBox(height: 12),
              _construirSeletorQuantidade(),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _salvando ? null : _salvar,
                icon: _salvando
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save),
                label: Text(_salvando ? 'Salvando...' : 'Salvar carta'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Lista suspensa com as sugestões de nome, logo abaixo do campo.
  Widget _construirSugestoes() {
    if (!_buscandoSugestoes && _sugestoes.isEmpty) {
      return const SizedBox.shrink();
    }
    return Card(
      margin: const EdgeInsets.only(top: 4),
      elevation: 6,
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 260),
        child: _buscandoSugestoes
            ? const Padding(
                padding: EdgeInsets.all(14),
                child: Row(
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 12),
                    Text('Buscando nomes...'),
                  ],
                ),
              )
            : ListView(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                children: [
                  for (final nome in _sugestoes)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.catching_pokemon, size: 20),
                      title: Text(nome),
                      onTap: () => _escolherSugestao(nome),
                    ),
                ],
              ),
      ),
    );
  }

  /// Imagem oficial (quando a carta foi encontrada no catálogo) dentro da
  /// "tela" da Pokédex. Sem carta encontrada, mostra o ícone do tipo.
  Widget _construirImagem() {
    return Center(
      child: SizedBox(
        height: 300,
        child: TelaPokedex(
          child: AspectRatio(
            aspectRatio: 63 / 88,
            child: Stack(
              fit: StackFit.expand,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: FotoCarta(
                    key: ValueKey(_imagemUrl),
                    imagemUrl: _imagemUrl,
                    tipo: _tipo,
                    altaQualidade: true,
                    tamanhoIcone: 72,
                  ),
                ),
                if (_buscandoCarta)
                  const ColoredBox(
                    color: Colors.black45,
                    child: Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _construirSeletorQuantidade() {
    return InputDecorator(
      decoration: const InputDecoration(
        labelText: 'Quantidade',
        border: OutlineInputBorder(),
      ),
      child: Row(
        children: [
          IconButton.outlined(
            onPressed:
                _quantidade > 1 ? () => setState(() => _quantidade--) : null,
            icon: const Icon(Icons.remove),
          ),
          Expanded(
            child: Text(
              '$_quantidade',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          IconButton.outlined(
            onPressed:
                _quantidade < 99 ? () => setState(() => _quantidade++) : null,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
    );
  }
}
