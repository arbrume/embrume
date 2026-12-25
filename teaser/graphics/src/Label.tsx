import { AbsoluteFill, Easing, interpolate, useCurrentFrame } from "remotion";
import "./fonts";

const ease = { extrapolateLeft: "clamp", extrapolateRight: "clamp", easing: Easing.bezier(0.16, 1, 0.3, 1) } as const;

/** The name of a tree or of a place, beside a thin upright line. */
export const Label: React.FC<{ name: string; latin: string; frames: number; top?: number }> = ({ name, latin, frames, top = 700 }) => {
  const f = useCurrentFrame();
  const out = interpolate(f, [frames - 24, frames - 1], [1, 0], { ...ease, easing: Easing.inOut(Easing.quad) });
  const line = interpolate(f, [0, 34], [0, 1], ease);
  const word = (from: number) => ({
    transform: `translateX(${interpolate(f, [from, from + 40], [-26, 0], ease)}px)`,
    opacity: interpolate(f, [from, from + 30], [0, 1], ease),
  });
  return (
    <AbsoluteFill style={{ opacity: out }}>
      <div style={{ position: "absolute", left: 120, top, display: "flex", textShadow: "0 0 18px rgba(0,0,0,.55), 0 2px 4px rgba(0,0,0,.5)" }}>
        <div style={{ width: 4, height: latin ? 122 : 78, background: "#ECE9E1", transformOrigin: "50% 100%", transform: `scaleY(${line})`, boxShadow: "0 0 12px rgba(0,0,0,.5)" }} />
        <div style={{ marginLeft: 26, color: "#ECE9E1" }}>
          <div style={{ fontFamily: "Barlow Medium", fontSize: 66, lineHeight: "76px", letterSpacing: 2, ...word(8) }}>{name}</div>
          {latin ? <div style={{ fontFamily: "Barlow Italic", fontSize: 40, lineHeight: "46px", letterSpacing: 1, ...word(16) }}>{latin}</div> : null}
        </div>
      </div>
    </AbsoluteFill>
  );
};
