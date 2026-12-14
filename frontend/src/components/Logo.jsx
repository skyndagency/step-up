import React from "react";

/** Logo STEP-Up : quatre marches qui montent, la dernière en jaune.
    animated : les marches s'élèvent l'une après l'autre au chargement (désactivé si l'appareil demande moins de mouvement). */
export function StepUpLogo({ size = 40, animated = false, tones = ["#d6d9fc", "#b9b9f9", "#533afd", "#F7C918"], className = "" }) {
  const bars = [[8, 82, 30], [36, 62, 50], [64, 42, 70], [92, 34, 78]];
  return (
    <svg viewBox="0 0 120 120" width={size} height={size} className={`su-logo${animated ? " su-logo-anim" : ""} ${className}`.trim()} aria-hidden="true" focusable="false">
      {bars.map(([x, y, h], i) => <rect key={x} x={x} y={y} width="22" height={h} rx="3" fill={tones[i]} style={{ animationDelay: `${0.15 + i * 0.14}s` }} />)}
    </svg>
  );
}
