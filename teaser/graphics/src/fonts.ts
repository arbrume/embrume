import { staticFile, delayRender, continueRender } from "remotion";

const wait = delayRender("fonts");
Promise.all(
  [["Medium", "BarlowMedium.ttf"], ["Italic", "BarlowItalic.ttf"]].map(([name, file]) =>
    new FontFace("Barlow " + name, `url(${staticFile(file)})`).load().then((f) => (document.fonts as unknown as Set<FontFace>).add(f)),
  ),
).then(() => continueRender(wait));
