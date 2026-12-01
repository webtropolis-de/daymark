import { DotLottie } from "./dotlottie.js";

const animation = new URLSearchParams(location.search).get("animation");
const signal = (event) => window.webkit.messageHandlers.daymarkMotion.postMessage(event);

if (animation === "daylight" || animation === "celebration") {
  DotLottie.setWasmUrl(new URL("./dotlottie-player.wasm", location.href).href);

  const player = new DotLottie({
    canvas: document.querySelector("canvas"),
    src: new URL(`./${animation}.json`, location.href).href,
    autoplay: true,
    loop: false,
    layout: { fit: "contain" },
    renderConfig: { autoResize: true, freezeOnOffscreen: false }
  });

  const showFirstFrame = () => {
    player.removeEventListener("render", showFirstFrame);
    signal("ready");
  };
  const finish = () => {
    player.destroy();
    signal("finished");
  };

  player.addEventListener("render", showFirstFrame);
  player.addEventListener("complete", finish);
  player.addEventListener("loadError", finish);
  player.addEventListener("renderError", finish);
} else {
  signal("finished");
}
