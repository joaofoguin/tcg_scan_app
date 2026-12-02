import 'package:flutter/material.dart';

import '../models/carta.dart';
import '../theme/pokedex_tema.dart';
import 'foto_carta.dart';
import 'pokedex_widgets.dart';

/// Item da grade, no estilo de uma ficha da Pokédex:
/// número "#006", imagem, nome e o tipo em uma pílula colorida.
class CartaTile extends StatelessWidget {
  final Carta carta;
  final VoidCallback onTap;

  const CartaTile({super.key, required this.carta, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    numeroPokedex(carta.numero),
                    style: const TextStyle(
                      fontFamily: fonteMono,
                      fontWeight: FontWeight.bold,
                      color: Colors.black45,
                      fontSize: 12,
                    ),
                  ),
                  const Spacer(),
                  // Selo com a quantidade quando há cartas repetidas.
                  if (carta.quantidade > 1)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 1),
                      decoration: BoxDecoration(
                        color: CoresPokedex.carcaca,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'x${carta.quantidade}',
                        style: const TextStyle(
                          color: CoresPokedex.textoLcd,
                          fontFamily: fonteMono,
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Expanded(
                child: Center(
                  child: AspectRatio(
                    aspectRatio: 63 / 88,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Hero(
                        tag: 'foto_${carta.id}',
                        child: FotoCarta(
                          imagemUrl: carta.imagemUrl,
                          tipo: carta.tipo,
                          // Cartas da coleção: guarda a imagem para offline.
                          guardarOffline: true,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                carta.nome,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
              Text(
                carta.colecao.isEmpty ? carta.raridade : carta.colecao,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 4),
              TipoBadge(tipo: carta.tipo, pequeno: true),
            ],
          ),
        ),
      ),
    );
  }
}
