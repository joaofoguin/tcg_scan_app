import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

/// Possíveis resultados ao tentar obter a foto de uma carta.
enum StatusFoto {
  sucesso,
  cancelado,
  permissaoNegada,
  permissaoNegadaPermanente,
  erro,
}

/// Resultado devolvido para a tela, com o caminho da foto quando der certo.
class ResultadoFoto {
  final StatusFoto status;
  final String? caminho;
  final String? mensagemErro;

  const ResultadoFoto(this.status, {this.caminho, this.mensagemErro});
}

/// Cuida de tudo o que envolve a câmera: pedir permissão,
/// abrir a câmera (ou a galeria) e guardar a foto na pasta do app.
class CameraService {
  final ImagePicker _picker = ImagePicker();

  /// Pede a permissão da câmera no momento do uso e, se o usuário
  /// permitir, abre a câmera para fotografar a carta.
  Future<ResultadoFoto> tirarFoto() async {
    PermissionStatus permissao = await Permission.camera.status;
    if (!permissao.isGranted) {
      permissao = await Permission.camera.request();
    }

    // "Não perguntar novamente": só o usuário pode liberar nas configurações.
    if (permissao.isPermanentlyDenied) {
      return const ResultadoFoto(StatusFoto.permissaoNegadaPermanente);
    }
    if (!permissao.isGranted) {
      return const ResultadoFoto(StatusFoto.permissaoNegada);
    }

    return _obterImagem(ImageSource.camera);
  }

  /// Escolhe uma foto que já existe na galeria.
  /// No Android 13+ o seletor de fotos do sistema não exige permissão,
  /// por isso essa é a alternativa quando a câmera é negada.
  Future<ResultadoFoto> escolherDaGaleria() {
    return _obterImagem(ImageSource.gallery);
  }

  Future<ResultadoFoto> _obterImagem(ImageSource origem) async {
    try {
      final XFile? imagem = await _picker.pickImage(
        source: origem,
        maxWidth: 1200, // reduz o tamanho para não ocupar muito espaço
        imageQuality: 85,
      );

      // O usuário fechou a câmera/galeria sem escolher nada.
      if (imagem == null) {
        return const ResultadoFoto(StatusFoto.cancelado);
      }

      final caminho = await _copiarParaPastaDoApp(imagem);
      return ResultadoFoto(StatusFoto.sucesso, caminho: caminho);
    } catch (e) {
      return ResultadoFoto(
        StatusFoto.erro,
        mensagemErro: 'Não foi possível obter a foto. Tente novamente.',
      );
    }
  }

  /// O image_picker devolve a foto em uma pasta temporária, que o sistema
  /// pode limpar. Por isso copiamos para a pasta de documentos do app.
  Future<String> _copiarParaPastaDoApp(XFile imagem) async {
    final pastaDocumentos = await getApplicationDocumentsDirectory();
    final pastaCartas = Directory('${pastaDocumentos.path}/cartas');
    if (!await pastaCartas.exists()) {
      await pastaCartas.create(recursive: true);
    }

    final nomeArquivo = 'carta_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final destino = '${pastaCartas.path}/$nomeArquivo';
    await imagem.saveTo(destino);
    return destino;
  }

  /// Apaga a foto do aparelho (usado ao excluir ou trocar a foto da carta).
  Future<void> apagarFoto(String? caminho) async {
    if (caminho == null) return;
    final arquivo = File(caminho);
    if (await arquivo.exists()) {
      await arquivo.delete();
    }
  }

  /// Abre a tela de configurações do app, para o usuário liberar a câmera.
  Future<bool> abrirConfiguracoes() => openAppSettings();
}
