import 'package:flutter/material.dart';

import '../models/carta.dart';
import '../services/armazenamento_service.dart';
import '../services/camera_service.dart';
import '../utils/tipos_carta.dart';
import '../widgets/foto_carta.dart';

/// Tela para cadastrar uma carta nova ou editar uma existente.
/// Aqui o usuário fotografa a carta com a câmera.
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
  final CameraService _camera = CameraService();
  final ArmazenamentoService _armazenamento = ArmazenamentoService();

  late final TextEditingController _nomeController;
  late final TextEditingController _numeroController;
  late final TextEditingController _colecaoController;
  late String _tipo;
  late String _raridade;
  late int _quantidade;
  late StatusCarta _status;
  String? _fotoPath;

  bool _processandoFoto = false;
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
    _fotoPath = carta?.fotoPath;
  }

  @override
  void dispose() {
    _nomeController.dispose();
    _numeroController.dispose();
    _colecaoController.dispose();
    super.dispose();
  }

  // ---------- Câmera ----------

  Future<void> _tirarFoto() async {
    setState(() => _processandoFoto = true);
    final resultado = await _camera.tirarFoto();
    if (!mounted) return;
    setState(() => _processandoFoto = false);
    _tratarResultadoFoto(resultado);
  }

  Future<void> _escolherDaGaleria() async {
    setState(() => _processandoFoto = true);
    final resultado = await _camera.escolherDaGaleria();
    if (!mounted) return;
    setState(() => _processandoFoto = false);
    _tratarResultadoFoto(resultado);
  }

  /// Decide o que mostrar para cada resultado, inclusive quando a
  /// permissão é negada: o app avisa e continua funcionando.
  void _tratarResultadoFoto(ResultadoFoto resultado) {
    switch (resultado.status) {
      case StatusFoto.sucesso:
        setState(() => _fotoPath = resultado.caminho);
      case StatusFoto.cancelado:
        break; // o usuário desistiu, nada a fazer
      case StatusFoto.permissaoNegada:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 6),
            content: const Text(
              'Permissão da câmera negada. Sem ela não dá para fotografar '
              'a carta, mas você pode escolher uma foto da galeria ou '
              'salvar a carta sem foto.',
            ),
            action: SnackBarAction(
              label: 'GALERIA',
              onPressed: _escolherDaGaleria,
            ),
          ),
        );
      case StatusFoto.permissaoNegadaPermanente:
        _mostrarDialogoCameraBloqueada();
      case StatusFoto.erro:
        _mostrarMensagem(resultado.mensagemErro ?? 'Erro ao obter a foto.');
    }
  }

  /// Quando o usuário marcou "não perguntar novamente", só é possível
  /// liberar a câmera pelas configurações do aparelho.
  void _mostrarDialogoCameraBloqueada() {
    showDialog<void>(
      context: context,
      builder: (contextoDialogo) => AlertDialog(
        icon: const Icon(Icons.no_photography),
        title: const Text('Câmera bloqueada'),
        content: const Text(
          'A permissão da câmera foi negada e o Android não vai perguntar '
          'de novo. Para fotografar cartas, libere a câmera nas '
          'configurações do app. Enquanto isso, você pode usar a galeria.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(contextoDialogo);
              _escolherDaGaleria();
            },
            child: const Text('Usar galeria'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(contextoDialogo);
              _camera.abrirConfiguracoes();
            },
            child: const Text('Abrir configurações'),
          ),
        ],
      ),
    );
  }

  // ---------- Salvar ----------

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
      fotoPath: _fotoPath,
      // Mantém o vínculo com o catálogo quando a carta veio da busca.
      imagemUrl: original?.imagemUrl,
      catalogoId: original?.catalogoId,
      criadaEm: original?.criadaEm ?? DateTime.now(),
    );

    try {
      await _armazenamento.salvarCarta(carta);

      // Se a foto foi trocada ou removida, apaga o arquivo antigo.
      if (original?.fotoPath != null && original!.fotoPath != _fotoPath) {
        await _camera.apagarFoto(original.fotoPath);
      }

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

  // ---------- Interface ----------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_editando ? 'Editar carta' : 'Nova carta')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _construirAreaDaFoto(),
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
              onPressed: _salvando || _processandoFoto ? null : _salvar,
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
    );
  }

  Widget _construirAreaDaFoto() {
    return Column(
      children: [
        Center(
          child: SizedBox(
            height: 280,
            child: AspectRatio(
              aspectRatio: 63 / 88, // proporção de uma carta real
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (_fotoPath != null ||
                        widget.cartaExistente?.imagemUrl != null)
                      FotoCarta(
                        caminho: _fotoPath,
                        imagemUrl: widget.cartaExistente?.imagemUrl,
                        tipo: _tipo,
                      )
                    else
                      Container(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.photo_camera_outlined, size: 48),
                            SizedBox(height: 8),
                            Text(
                              'Fotografe a frente\nda carta',
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    // Mensagem de carregamento enquanto a foto é processada.
                    if (_processandoFoto)
                      Container(
                        color: Colors.black54,
                        child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            CircularProgressIndicator(color: Colors.white),
                            SizedBox(height: 8),
                            Text(
                              'Processando foto...',
                              style: TextStyle(color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.tonalIcon(
              onPressed: _processandoFoto ? null : _tirarFoto,
              icon: const Icon(Icons.photo_camera),
              label: Text(_fotoPath == null ? 'Câmera' : 'Tirar outra'),
            ),
            OutlinedButton.icon(
              onPressed: _processandoFoto ? null : _escolherDaGaleria,
              icon: const Icon(Icons.photo_library),
              label: const Text('Galeria'),
            ),
            if (_fotoPath != null)
              TextButton.icon(
                onPressed: () => setState(() => _fotoPath = null),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Remover'),
              ),
          ],
        ),
      ],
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
