alter table public.stage_elements
  drop constraint stage_elements_type_check;

alter table public.stage_elements
  add constraint stage_elements_type_check check (
    type in (
      'ipscStandart',
      'ipscMini',
      'nsIpsc',
      'nsIpscMini',
      'ipscMikro',
      'ipscStandartStack3',
      'ipscStandartStack2',
      'ipscMiniStack3',
      'ipscMiniStack2',
      'popper',
      'miniPopper',
      'popperNs',
      'popperNsMini',
      'roundPlate',
      'roundPlateNs',
      'squarePlate',
      'squarePlateNs',
      'texasStar',
      'activatorPad',
      'moverTarget',
      'upDownTarget',
      'vbBarrel',
      'vbBarrelOpen',
      'vbBarrier05',
      'vbBarrierSq05',
      'vbBarrier1',
      'vbBarrier2',
      'vbBarrier3',
      'vbPallet',
      'doorWindowSmall',
      'swingPlatform',
      'faultLine',
      'stopTape',
      'dashedLine',
      'spMarker',
      'xxMarker',
      'cone',
      'redOutline',
      'shootingPosition'
    )
  ) not valid;
