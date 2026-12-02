/// Uma carta do catálogo online (resultado da busca na API TCGdex).
/// Só tem o básico; os detalhes completos são buscados ao adicionar.
class CartaCatalogo {
  final String id; // ex.: "sv03.5-006"
  final String nome; // ex.: "Charizard ex"
  final String numeroLocal; // ex.: "006"
  final String? imagemBase; // URL sem qualidade/extensão

  const CartaCatalogo({
    required this.id,
    required this.nome,
    required this.numeroLocal,
    this.imagemBase,
  });

  /// Imagem pequena, para a grade de resultados.
  String? get imagemPequena =>
      imagemBase == null ? null : '$imagemBase/low.webp';

  /// Imagem grande, para a pré-visualização.
  String? get imagemGrande =>
      imagemBase == null ? null : '$imagemBase/high.webp';

  factory CartaCatalogo.fromJson(Map<String, dynamic> json) {
    return CartaCatalogo(
      id: json['id'] as String,
      nome: json['name'] as String? ?? '',
      numeroLocal: json['localId'] as String? ?? '',
      imagemBase: json['image'] as String?,
    );
  }
}
