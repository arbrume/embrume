import { AbsoluteFill, Easing, interpolate, useCurrentFrame } from "remotion";
import logo from "./logo.json";
import "./fonts";

const BG = "#222222", INK = "#222222", PALE = "#f1eee4";
const FOG = "#97aaaf", MIST = "#b0c2c6", HAZE = "#c5d8dc", DEEP = "#4b636b", SWELL = "#718990";
const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;
const ramp = (f: number, a: number, b: number, easing = Easing.bezier(0.22, 1, 0.36, 1)) =>
  interpolate(f, [a, b], [0, 1], { ...clamp, easing });
const SIDE = 730;
/** When each limb starts, in the order of `logo.limbs`: twigs after the limb that bears them. */
const START = [34, 60, 62, 62, 84, 70, 74, 62, 92, 78, 76, 92, 66, 74];

/** The wind bends the tree more and more toward its tips. */
const bend = ([x, y]: number[], sway: number) => {
  const h = Math.max(0, 660 - y) / 480;
  return `${(x + sway * h * h).toFixed(2)} ${(y + sway * 0.2 * h * h).toFixed(2)}`;
};

export const Reveal: React.FC = () => {
  const f = useCurrentFrame();
  const settle = 1 - ramp(f, 0, 250, Easing.out(Easing.cubic));
  const sway = 20 * Math.exp(-Math.max(0, f - 100) / 48) * Math.sin(Math.max(0, f - 100) / 11);
  const wave = ramp(f, 82, 146, Easing.bezier(0.3, 0, 0.2, 1));
  const swell = ramp(f, 20, 96);
  const whole = ramp(f, 138, 154, Easing.linear);
  const tree = `M${logo.tree.map((p) => bend(p, sway)).join(" L")} Z`;
  const tile = 440, top = 158, k = 0.64;
  const foot = top + tile + 82 + logo.high * k;
  const fog = (drift: number) => `translate(${SIDE / 2 + drift * settle} 0) scale(${1 + 0.4 * settle} 1) translate(${-SIDE / 2} 0)`;
  return (
    <AbsoluteFill>
      <AbsoluteFill style={{ background: BG, opacity: ramp(f, 0, 38, Easing.inOut(Easing.quad)) }} />
      <svg width={1920} height={1080} viewBox="0 0 1920 1080" style={{ position: "absolute" }}>
        <defs>
          <clipPath id="tile"><rect width={SIDE} height={SIDE} /></clipPath>
          <mask id="grown" maskUnits="userSpaceOnUse" x="0" y="0" width={SIDE} height={SIDE}>
            {logo.limbs.map(([width, ...points], i) => {
              const g = ramp(f, START[i], START[i] + 44, Easing.out(Easing.cubic));
              return g > 0.005 ? (
                <path key={i} d={`M${(points as number[][]).map((p) => bend(p, sway)).join(" L")}`} fill="none" stroke="white" strokeWidth={12 + ((width as number) - 12) * ramp(f, START[i] + 16, START[i] + 58, Easing.inOut(Easing.quad))}
                  strokeLinejoin="round" strokeLinecap="round" pathLength={1} strokeDasharray={`${g} 2`} />
              ) : null;
            })}
          </mask>
        </defs>
        <g transform={`translate(${960 - tile / 2} ${top}) scale(${tile / SIDE})`} clipPath="url(#tile)" opacity={ramp(f, 14, 50)}>
          <rect width={SIDE} height={SIDE} fill={FOG} />
          <path d={logo.back} fill={MIST} transform={fog(-120)} opacity={ramp(f, 18, 90)} />
          <path d={logo.front} fill={HAZE} transform={fog(130)} opacity={ramp(f, 26, 104)} />
          <path d={logo.behind} fill={SWELL} transform={`translate(0 ${(1 - swell) * 150})`} />
          <path d={tree} fill={INK} mask="url(#grown)" />
          {whole > 0 ? <path d={tree} fill={INK} opacity={whole} /> : null}
          <g transform={`translate(${(1 - wave) * -230} ${(1 - wave) * 190})`}>
            <path d={logo.wave + " M-500 690 H-9 V1200 H-500 Z M-500 739 H1200 V1200 H-500 Z M739 658 H1200 V1200 H739 Z"} fill={DEEP} />
            <path d={logo.foam} fill={PALE} />
          </g>
        </g>
        <g transform={`translate(${960 - (logo.wide * k) / 2} ${foot}) scale(${k})`}>
          {logo.letters.map(([d, x, y], i) => {
            const s = ramp(f, 142 + i * 7, 204 + i * 7);
            return <path key={i} d={d as string} fill={PALE} opacity={s} transform={`translate(${(x as number) + (1 - s) * 50} ${y})`} style={{ filter: s < 1 ? `blur(${(1 - s) * 14}px)` : undefined }} />;
          })}
        </g>
      </svg>
      <div style={{ position: "absolute", top: foot + 40, width: "100%", textAlign: "center", color: FOG, fontFamily: "Barlow Medium", fontSize: 34, letterSpacing: 7, opacity: ramp(f, 250, 300) }}>
        A game in the making
      </div>
    </AbsoluteFill>
  );
};
