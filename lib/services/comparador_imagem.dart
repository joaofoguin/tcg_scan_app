import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// "Assinatura de cor" da carta: um histograma de matiz (18 faixas de cor,
/// de 20° cada) mais uma faixa para tons de cinza.
///
/// É uma versão simples da "impressão digital" de imagem que os apps de
/// scan usam. Testamos também o dHash (hash de formas), mas ele exige a
/// carta alinhada; o histograma de cor não depende da carta estar alinhada
/// na foto (a câmera pega a carta com bordas, inclinada e em outra escala).
/// Também usa só o matiz (qual é a cor), e não o quanto ela é clara ou
/// saturada, porque isso muda muito com a luz e a câmera. Cada pixel é
/// dividido entre as duas faixas mais próximas, para uma cor no limite
/// entre duas faixas não "pular" de uma para a outra.
/// Serve para separar edições da mesma carta: a normal, a full art e a de
/// ilustração especial têm paletas de cores bem diferentes.
List<double> assinaturaDeCor(img.Image imagem) {
  // Usa só o miolo (descarta 12% de cada lado), onde quase não há fundo.
  final x0 = (imagem.width * 0.12).round();
  final y0 = (imagem.height * 0.12).round();
  final miolo = img.copyResize(
    img.copyCrop(imagem,
        x: x0,
        y: y0,
        width: imagem.width - 2 * x0,
        height: imagem.height - 2 * y0),
    width: 64,
    height: 90,
    interpolation: img.Interpolation.average,
  );

  const faixasDeMatiz = 18;
  final contagem = List<double>.filled(faixasDeMatiz + 1, 0);
  for (final pixel in miolo) {
    final hsv = rgbParaHsv(pixel.r / 255, pixel.g / 255, pixel.b / 255);
    final (matiz, saturacao, valor) = hsv;
    if (saturacao < 0.2 || valor < 0.15) {
      contagem[faixasDeMatiz]++; // cinza / quase preto
    } else {
      // Posição contínua na roda de cores (centro de cada faixa = x.5).
      final posicao = matiz / 360 * faixasDeMatiz - 0.5;
      final faixa = posicao.floor();
      final peso = posicao - faixa; // quanto vai para a faixa seguinte
      contagem[faixa % faixasDeMatiz] += 1 - peso;
      contagem[(faixa + 1) % faixasDeMatiz] += peso;
    }
  }
  final total = contagem.fold<double>(0, (a, b) => a + b);
  return [for (final c in contagem) c / total];
}

/// Semelhança entre duas assinaturas de cor (interseção de histogramas):
/// 1.0 = mesma distribuição de cores, 0.0 = nada em comum.
double semelhancaDeCor(List<double> a, List<double> b) {
  var soma = 0.0;
  for (var i = 0; i < a.length; i++) {
    soma += a[i] < b[i] ? a[i] : b[i];
  }
  return soma;
}

/// Converte RGB (0..1) para matiz (0..360), saturação e valor (0..1).
(double, double, double) rgbParaHsv(num r, num g, num b) {
  final maximo = [r, g, b].reduce((x, y) => x > y ? x : y).toDouble();
  final minimo = [r, g, b].reduce((x, y) => x < y ? x : y).toDouble();
  final delta = maximo - minimo;
  double matiz = 0;
  if (delta > 0) {
    if (maximo == r) {
      matiz = 60 * (((g - b) / delta) % 6);
    } else if (maximo == g) {
      matiz = 60 * ((b - r) / delta + 2);
    } else {
      matiz = 60 * ((r - g) / delta + 4);
    }
  }
  if (matiz < 0) matiz += 360;
  final saturacao = maximo == 0 ? 0.0 : delta / maximo;
  return (matiz, saturacao, maximo);
}

/// Assinatura de cor da carta na foto da câmera (área da moldura).
/// Feito para rodar em outro isolate (compute). Null se não der para ler.
List<double>? assinaturaDaFotoDaCamera(String caminho) {
  final foto = img.decodeImage(File(caminho).readAsBytesSync());
  if (foto == null) return null;
  return assinaturaDeCor(areaVisivelDaCarta(foto));
}

/// Assinatura de cor de uma imagem baixada (imagem oficial do catálogo).
List<double>? assinaturaDosBytes(Uint8List bytes) {
  final imagem = img.decodeImage(bytes);
  if (imagem == null) return null;
  return assinaturaDeCor(imagem);
}

/// Recorta da foto a área que aparece na tela de scan: o centro da imagem
/// no formato de uma carta (63 x 88 mm). Já aplica a rotação da foto.
img.Image areaVisivelDaCarta(img.Image foto) {
  final imagem = img.bakeOrientation(foto);
  const proporcaoCarta = 63 / 88;
  var largura = imagem.width;
  var altura = imagem.height;
  if (imagem.width / imagem.height > proporcaoCarta) {
    largura = (imagem.height * proporcaoCarta).round();
  } else {
    altura = (imagem.width / proporcaoCarta).round();
  }
  return img.copyCrop(
    imagem,
    x: (imagem.width - largura) ~/ 2,
    y: (imagem.height - altura) ~/ 2,
    width: largura,
    height: altura,
  );
}
