import 'package:flutter/material.dart';

import '../models/carta.dart';
import '../services/armazenamento_service.dart';
import '../services/compartilhar_service.dart';
import '../theme/pokedex_tema.dart';
import '../widgets/captura_pokebola.dart';
import '../widgets/foto_carta.dart';
import '../widgets/pokedex_widgets.dart';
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

  Future<void> _moverDeLista() async {
    final indoParaColecao = _carta.status == StatusCarta.quero;
    // "Consegui!": a carta desejada foi capturada – animação da Pokébola.
    if (indoParaColecao) {
      await mostrarCapturaDaCarta(
        context,
        imagemUrl: _carta.imagemUrl,
        tipo: _carta.tipo,
      );
      if (!mounted) return;
    }
    await _atualizarCarta(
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
        content: Text('"${_carta.nome}" será removida da sua lista.'),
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
    final ehDaColecao = _carta.status == StatusCarta.tenho;

    return Scaffold(
      appBar: PokedexAppBar(
        titulo: 'Dados da carta',
        compacta: true,
        acoes: [
          IconButton(
            tooltip: 'Editar',
            onPressed: _editar,
            icon: const Icon(Icons.edit, color: Colors.white),
          ),
          IconButton(
            tooltip: 'Excluir',
            onPressed: _excluir,
            icon: const Icon(Icons.delete_outline, color: Colors.white),
          ),
        ],
      ),
      body: PainelPokedex(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // A carta aparece dentro da "tela" da Pokédex.
            Center(
              child: SizedBox(
                height: 400,
                child: TelaPokedex(
                  child: AspectRatio(
                    aspectRatio: 63 / 88,
                    child: Hero(
                      tag: 'foto_${_carta.id}',
                      child: FotoCarta(
                        imagemUrl: _carta.imagemUrl,
                        tipo: _carta.tipo,
                        tamanhoIcone: 96,
                        altaQualidade: true,
                        guardarOffline: true,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text(
                    _carta.nome,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                Text(
                  numeroPokedex(_carta.numero),
                  style: const TextStyle(
                    fontFamily: fonteMono,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.black38,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                TipoBadge(tipo: _carta.tipo),
                const SizedBox(width: 8),
                Icon(
                  ehDaColecao ? Icons.catching_pokemon : Icons.favorite,
                  size: 18,
                  color:
                      ehDaColecao ? CoresPokedex.vermelho : Colors.pinkAccent,
                ),
                const SizedBox(width: 4),
                Text(ehDaColecao ? 'Na coleção' : 'Desejada'),
              ],
            ),
            const SizedBox(height: 14),
            // Ficha de dados no visor escuro.
            VisorLcd(
              child: Column(
                children: [
                  _linhaDado('COLEÇÃO', _carta.colecao),
                  _linhaDado('NÚMERO', _carta.numero),
                  _linhaDado('RARIDADE', _carta.raridade),
                  _linhaDado('CADASTRO', _formatarData(_carta.criadaEm)),
                  if (ehDaColecao)
                    Row(
                      children: [
                        const Text('QUANTIDADE'),
                        const Spacer(),
                        _botaoVisor(
                          Icons.remove,
                          _carta.quantidade > 1
                              ? () => _alterarQuantidade(-1)
                              : null,
                        ),
                        SizedBox(
                          width: 44,
                          child: Text(
                            _carta.quantidade.toString().padLeft(2, '0'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        _botaoVisor(Icons.add, () => _alterarQuantidade(1)),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _compartilhando ? null : _compartilharCarta,
              icon: const Icon(Icons.share),
              label:
                  Text(_compartilhando ? 'Abrindo...' : 'Compartilhar carta'),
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
              icon: Icon(
                ehDaColecao ? Icons.favorite_border : Icons.catching_pokemon,
              ),
              label: Text(
                ehDaColecao
                    ? 'Mover para "Quero"'
                    : 'Consegui! Mover para a coleção',
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Uma linha "RÓTULO ........ valor" do visor.
  Widget _linhaDado(String rotulo, String valor) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 96, child: Text(rotulo)),
          Expanded(
            child: Text(
              valor.isEmpty ? '---' : valor,
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _botaoVisor(IconData icone, VoidCallback? aoTocar) {
    return IconButton.outlined(
      onPressed: aoTocar,
      visualDensity: VisualDensity.compact,
      color: CoresPokedex.textoLcd,
      style: IconButton.styleFrom(
        side: const BorderSide(color: CoresPokedex.textoLcd),
        disabledForegroundColor: Colors.white24,
      ),
      icon: Icon(icone, size: 18),
    );
  }
}
