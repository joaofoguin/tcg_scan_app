import 'package:flutter/material.dart';

import '../models/carta.dart';
import '../services/armazenamento_service.dart';
import '../utils/tipos_carta.dart';
import '../widgets/foto_carta.dart';
import '../widgets/pokedex_widgets.dart';

/// Tela para cadastrar uma carta à mão ou editar uma existente.
/// (Para cadastrar pela câmera, o app usa a tela de scan.)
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

  late final TextEditingController _nomeController;
  late final TextEditingController _numeroController;
  late final TextEditingController _colecaoController;
  late String _tipo;
  late String _raridade;
  late int _quantidade;
  late StatusCarta _status;

  bool _salvando = false;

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
  }

  @override
  void dispose() {
    _nomeController.dispose();
    _numeroController.dispose();
    _colecaoController.dispose();
    super.dispose();
  }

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
      // Mantém a imagem oficial quando a carta veio do scan ou da busca.
      imagemUrl: original?.imagemUrl,
      catalogoId: original?.catalogoId,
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: PokedexAppBar(
        titulo: _editando ? 'Editar carta' : 'Cadastrar à mão',
        compacta: true,
        carregando: _salvando,
      ),
      body: PainelPokedex(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _construirImagem(),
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
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nome da carta *',
                  hintText: 'Ex.: Pikachu ex',
                  border: OutlineInputBorder(),
                ),
                validator: (valor) => (valor == null || valor.trim().isEmpty)
                    ? 'Informe o nome da carta'
                    : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _numeroController,
                      decoration: const InputDecoration(
                        labelText: 'Número',
                        hintText: '025/165',
                        border: OutlineInputBorder(),
                      ),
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

  /// Imagem oficial (quando a carta veio do catálogo) dentro da "tela"
  /// da Pokédex. Cartas cadastradas à mão mostram o ícone do tipo.
  Widget _construirImagem() {
    return Center(
      child: SizedBox(
        height: 300,
        child: TelaPokedex(
          child: AspectRatio(
            aspectRatio: 63 / 88,
            child: FotoCarta(
              imagemUrl: widget.cartaExistente?.imagemUrl,
              tipo: _tipo,
              tamanhoIcone: 72,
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
