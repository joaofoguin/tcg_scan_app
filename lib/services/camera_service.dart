import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

/// Situação da permissão da câmera.
enum StatusPermissao { concedida, negada, negadaPermanente }

/// Cuida da permissão da câmera e da escolha de imagem na galeria.
/// O app NÃO guarda as fotos: elas só servem para reconhecer a carta,
/// e a imagem que fica no app é a oficial, vinda do catálogo.
class CameraService {
  /// Pede a permissão da câmera no momento em que ela vai ser usada.
  Future<StatusPermissao> pedirPermissao() async {
    PermissionStatus status = await Permission.camera.status;
    if (!status.isGranted) {
      status = await Permission.camera.request();
    }
    // "Não perguntar novamente": só o usuário pode liberar nas configurações.
    if (status.isPermanentlyDenied) return StatusPermissao.negadaPermanente;
    if (!status.isGranted) return StatusPermissao.negada;
    return StatusPermissao.concedida;
  }

  /// Alternativa quando a câmera é negada: escolher uma imagem da carta
  /// na galeria. No Android 13+ o seletor de fotos não exige permissão.
  /// Devolve o caminho temporário da imagem, ou null se o usuário desistir.
  Future<String?> escolherDaGaleria() async {
    final XFile? imagem = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
    );
    return imagem?.path;
  }

  /// Abre a tela de configurações do app, para o usuário liberar a câmera.
  Future<bool> abrirConfiguracoes() => openAppSettings();
}
