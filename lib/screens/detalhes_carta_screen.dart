import 'package:flutter/material.dart';

import '../models/carta.dart';
import '../services/armazenamento_service.dart';
import '../services/camera_service.dart';
import '../services/compartilhar_service.dart';
import '../utils/tipos_carta.dart';
import '../widgets/foto_carta.dart';
import 'cadastro_carta_screen.dart';

/// Mostra uma carta em detalhes, com as ações:
/// compartilhar, pesquisar preço, mudar quantidade, mover entre
/// coleção/desejos, editar e excluir.
class DetalhesCartaScreen extends StatefulWidget {
  final Carta carta;

  const DetalhesCartaScreen({super.key, required this.carta});

  @override
  State<DetalhesCartaScreen> createState() => _DetalhesCartaScreenState();
}

class _DetalhesCartaScreenState extends State<DetalhesCartaScreen> {
  final ArmazenamentoService _armazenamento = ArmazenamentoService();
  final CompartilharService _compartilhar = CompartilharService();
  final CameraService _camera = CameraService();

  late Carta _carta;
  bool _compartilhando = false;

  @override
  void initState() {
    super.initState();
    _carta = widget.carta;
  }

  /// Salva a carta alterada e atualiza a tela.
  Future<void> _atualizarCarta(Carta nova, String mensagem) async {
    try {
      await _armazenamento.salvarCarta(nova);
      if (!mounted) return;
      setState(() => _carta = nova);
      _mostrarMensagem(mensagem);
    } catch (e) {
      _mostrarMensagem('Não foi possível salvar a alteração.');
    }
  }

  void _alterarQuantidade(int diferenca) {
    final nova = (_carta.quantidade + diferenca).clamp(1, 99);
    if (nova == _carta.quantidade) return;
    _atualizarCarta(
      _carta.copyWith(quantidade: nova),
      'Quantidade: $nova',
    );
  }

  void _moverDeLista() {
    final indoParaColecao = _carta.status == StatusCarta.quero;
    _atualizarCarta(
      _carta.copyWith(
        status: indoParaColecao ? StatusCarta.tenho : StatusCarta.quero,
      ),
      indoParaColecao
          ? 'Uhul! Carta movida para Minha coleção 🎉'
          : 'Carta movida para a lista Quero',
    );
  }

  Future<void> _compartilharCarta() async {
    setState(() => _compartilhando = true);
    try {
      await _compartilhar.compartilharCarta(_carta);
    } catch (e) {
      _mostrarMensagem('Não foi possível abrir o compartilhamento.');
    } finally {
      if (mounted) setState(() => _compartilhando = false);
    }
  }

  Future<void> _pesquisarPreco() async {
    try {
      final abriu = await _compartilhar.pesquisarPreco(_carta);
      if (!abriu) _mostrarMensagem('Nenhum navegador encontrado.');
    } catch (e) {
      _mostrarMensagem('Não foi possível abrir o navegador.');
    }
  }

  Future<void> _editar() async {
    final editada = await Navigator.push<Carta>(
      context,
      MaterialPageRoute(
        builder: (context) => CadastroCartaScreen(cartaExistente: _carta),
      ),
    );
    if (editada != null && mounted) {
      setState(() => _carta = editada);
    }
  }

  Future<void> _excluir() async {
    final confirmou = await showDialog<bool>(
      context: context,
      builder: (contextoDialogo) => AlertDialog(
        title: const Text('Excluir carta?'),
        content: Text('"${_carta.nome}" será removida e a foto apagada.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(contextoDialogo, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(contextoDialogo, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmou != true) return;

    try {
      await _armazenamento.excluirCarta(_carta.id);
      await _camera.apagarFoto(_carta.fotoPath);
      if (!mounted) return;
      _mostrarMensagem('Carta excluída.');
      Navigator.pop(context);
    } catch (e) {
      _mostrarMensagem('Não foi possível excluir a carta.');
    }
  }

  void _mostrarMensagem(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texto)));
  }

  String _formatarData(DateTime data) {
    String doisDigitos(int n) => n.toString().padLeft(2, '0');
    return '${doisDigitos(data.day)}/${doisDigitos(data.month)}/${data.year}';
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final ehDaColecao = _carta.status == StatusCarta.tenho;
    final corTipo = corDoTipo(_carta.tipo);

    return Scaffold(
      appBar: AppBar(
        title: Text(_carta.nome),
        actions: [
          IconButton(
            tooltip: 'Editar',
            onPressed: _editar,
            icon: const Icon(Icons.edit),
          ),
          IconButton(
            tooltip: 'Excluir',
            onPressed: _excluir,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: SizedBox(
              height: 360,
              child: AspectRatio(
                aspectRatio: 63 / 88,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Hero(
                    tag: 'foto_${_carta.id}',
                    child: FotoCarta(
                      caminho: _carta.fotoPath,
                      imagemUrl: _carta.imagemUrl,
                      tipo: _carta.tipo,
                      tamanhoIcone: 96,
                      altaQualidade: true,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            _carta.nome,
            textAlign: TextAlign.center,
            style: tema.textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          if (_carta.descricaoCurta.isNotEmpty)
            Text(
              _carta.descricaoCurta,
              textAlign: TextAlign.center,
              style: tema.textTheme.bodyMedium,
            ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Chip(
                avatar: Icon(iconeDoTipo(_carta.tipo), color: corTipo),
                label: Text(_carta.tipo),
                side: BorderSide(color: corTipo),
              ),
              Chip(
                avatar: const Icon(Icons.auto_awesome),
                label: Text(_carta.raridade),
              ),
              Chip(
                avatar: Icon(
                  ehDaColecao ? Icons.check_circle : Icons.favorite,
                ),
                label: Text(ehDaColecao ? 'Na coleção' : 'Desejada'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (ehDaColecao)
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    const Text('Quantidade'),
                    const Spacer(),
                    IconButton(
                      onPressed: _carta.quantidade > 1
                          ? () => _alterarQuantidade(-1)
                          : null,
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                    Text('${_carta.quantidade}',
                        style: tema.textTheme.titleLarge),
                    IconButton(
                      onPressed: () => _alterarQuantidade(1),
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _compartilhando ? null : _compartilharCarta,
            icon: const Icon(Icons.share),
            label: Text(_compartilhando ? 'Abrindo...' : 'Compartilhar carta'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _pesquisarPreco,
            icon: const Icon(Icons.travel_explore),
            label: const Text('Pesquisar preço na internet'),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: _moverDeLista,
            icon: Icon(ehDaColecao ? Icons.favorite_border : Icons.check),
            label: Text(
              ehDaColecao ? 'Mover para "Quero"' : 'Consegui! Mover para a coleção',
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Cadastrada em ${_formatarData(_carta.criadaEm)}',
            textAlign: TextAlign.center,
            style: tema.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
