import { registerRoot, Composition } from "remotion";
import { Reveal } from "./Reveal";
import { Label } from "./Label";

const size = { width: 1920, height: 1080, fps: 60 };

registerRoot(() => (
  <>
    <Composition id="Reveal" component={Reveal} durationInFrames={560} {...size} />
    <Composition id="Label" component={Label} durationInFrames={200} {...size}
      defaultProps={{ name: "Sugar maple", latin: "Acer saccharum", frames: 200 }}
      calculateMetadata={({ props }) => ({ durationInFrames: props.frames })} />
  </>
));
