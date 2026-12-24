enum PropCategory {
  visualBarriers('ДЕКОРАЦИИ'),
  ipscTargets('КАРТОННЫЕ МИШЕНИ'),
  steel('МЕТАЛЛИЧЕСКИЕ МИШЕНИ'),
  movers('ДВИЖУЩИЕСЯ И АКТИВАТОРЫ'),
  markers('МАРКЕРЫ СТЕЙДЖА');

  const PropCategory(this.label);

  final String label;
}

enum PropArchetype { billboard, floorDisc, floorLine, stageFrame }
