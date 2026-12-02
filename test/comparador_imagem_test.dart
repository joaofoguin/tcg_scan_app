import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:card_scanner_tcg/services/comparador_imagem.dart';

/// Imagem com duas faixas de cor (simula a paleta de uma carta).
img.Image cartaFalsa(img.Color cima, img.Color baixo) {
  final imagem = img.Image(width: 63, height: 88);
  img.fillRect(imagem, x1: 0, y1: 0, x2: 62, y2: 43, color: cima);
  img.fillRect(imagem, x1: 0, y1: 44, x2: 62, y2: 87, color: baixo);
  return imagem;
}

void main() {
  test('Mesma paleta mais clara continua parecida; outra paleta, não', () {
    final normal =
        cartaFalsa(img.ColorRgb8(220, 40, 40), img.ColorRgb8(240, 200, 30));
    final maisClara =
        cartaFalsa(img.ColorRgb8(250, 90, 90), img.ColorRgb8(255, 230, 90));
    final fullArt =
        cartaFalsa(img.ColorRgb8(120, 40, 200), img.ColorRgb8(30, 160, 220));

    final a = assinaturaDeCor(normal);
    expect(semelhancaDeCor(a, assinaturaDeCor(maisClara)), greaterThan(0.8));
    expect(semelhancaDeCor(a, assinaturaDeCor(fullArt)), lessThan(0.2));
  });

  test('Área visível da carta tem o formato 63x88', () {
    final foto = img.Image(width: 720, height: 1280);
    final area = areaVisivelDaCarta(foto);
    expect(area.width, 720);
    expect((area.width / area.height), closeTo(63 / 88, 0.01));
  });
}
