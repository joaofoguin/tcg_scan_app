import 'package:flutter/material.dart';

import '../models/carta.dart';
import '../utils/tipos_carta.dart';
import 'foto_carta.dart';

/// Item da grade de cartas da tela inicial.
class CartaTile extends StatelessWidget {
  final Carta carta;
  final VoidCallback onTap;

  const CartaTile({super.key, required this.carta, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Hero(
                    tag: 'foto_${carta.id}',
                    child: FotoCarta(
                      caminho: carta.fotoPath,
                      imagemUrl: carta.imagemUrl,
                      tipo: carta.tipo,
                    ),
                  ),
                  // Selo com a quantidade quando há cartas repetidas.
                  if (carta.quantidade > 1)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: tema.colorScheme.primary,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'x${carta.quantidade}',
                          style: TextStyle(
                            color: tema.colorScheme.onPrimary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    carta.nome,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tema.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    carta.descricaoCurta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tema.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(iconeDoTipo(carta.tipo),
                          size: 14, color: corDoTipo(carta.tipo)),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          carta.raridade,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tema.textTheme.labelSmall,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
