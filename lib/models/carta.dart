/// Indica se a carta já está na coleção ou se é uma carta desejada.
enum StatusCarta { tenho, quero }

/// Representa uma carta cadastrada pelo usuário.
class Carta {
  final String id;
  final String nome;
  final String numero; // ex.: "025/165"
  final String colecao; // ex.: "Escarlate e Violeta 151"
  final String tipo; // ex.: "Elétrico"
  final String raridade; // ex.: "Rara Holo"
  final int quantidade;
  final StatusCarta status;
  final String? fotoPath; // foto tirada pelo usuário, salva na pasta do app
  final String? imagemUrl; // imagem oficial vinda do catálogo (sem extensão)
  final String? catalogoId; // id da carta no catálogo TCGdex, ex.: "sv03.5-006"
  final DateTime criadaEm;

  const Carta({
    required this.id,
    required this.nome,
    required this.numero,
    required this.colecao,
    required this.tipo,
    required this.raridade,
    required this.quantidade,
    required this.status,
    required this.criadaEm,
    this.fotoPath,
    this.imagemUrl,
    this.catalogoId,
  });

  /// Texto curto "Coleção · Número" usado nas listas.
  String get descricaoCurta {
    if (colecao.isEmpty) return numero;
    if (numero.isEmpty) return colecao;
    return '$colecao · $numero';
  }

  /// Cria uma cópia alterando só os campos informados.
  Carta copyWith({
    String? nome,
    String? numero,
    String? colecao,
    String? tipo,
    String? raridade,
    int? quantidade,
    StatusCarta? status,
    String? fotoPath,
  }) {
    return Carta(
      id: id,
      nome: nome ?? this.nome,
      numero: numero ?? this.numero,
      colecao: colecao ?? this.colecao,
      tipo: tipo ?? this.tipo,
      raridade: raridade ?? this.raridade,
      quantidade: quantidade ?? this.quantidade,
      status: status ?? this.status,
      fotoPath: fotoPath ?? this.fotoPath,
      imagemUrl: imagemUrl,
      catalogoId: catalogoId,
      criadaEm: criadaEm,
    );
  }

  /// Converte para Map, para ser salvo como JSON no SharedPreferences.
  Map<String, dynamic> toJson() => {
        'id': id,
        'nome': nome,
        'numero': numero,
        'colecao': colecao,
        'tipo': tipo,
        'raridade': raridade,
        'quantidade': quantidade,
        'status': status.name,
        'fotoPath': fotoPath,
        'imagemUrl': imagemUrl,
        'catalogoId': catalogoId,
        'criadaEm': criadaEm.toIso8601String(),
      };

  /// Recria a carta a partir do JSON salvo.
  factory Carta.fromJson(Map<String, dynamic> json) {
    return Carta(
      id: json['id'] as String,
      nome: json['nome'] as String? ?? '',
      numero: json['numero'] as String? ?? '',
      colecao: json['colecao'] as String? ?? '',
      tipo: json['tipo'] as String? ?? 'Incolor',
      raridade: json['raridade'] as String? ?? 'Comum',
      quantidade: json['quantidade'] as int? ?? 1,
      status: StatusCarta.values.firstWhere(
        (s) => s.name == json['status'],
        orElse: () => StatusCarta.tenho,
      ),
      fotoPath: json['fotoPath'] as String?,
      imagemUrl: json['imagemUrl'] as String?,
      catalogoId: json['catalogoId'] as String?,
      criadaEm: DateTime.tryParse(json['criadaEm'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}
