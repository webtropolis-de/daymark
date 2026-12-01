import { readFile, writeFile } from "node:fs/promises";
import { crc32, deflateSync } from "node:zlib";

const assets = new URL("../Resources/Animations/", import.meta.url);
const readAsset = (name) => readFile(new URL(name, assets));
const pngSignature = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);

const runtime = await readAsset("dotlottie.js");
const { DotLottie } = await import(`data:text/javascript;base64,${runtime.toString("base64")}`);
const wasm = await readAsset("dotlottie-player.wasm");
DotLottie.setWasmUrl(`data:application/wasm;base64,${wasm.toString("base64")}`);
await DotLottie.preload();

function uint32(value) {
    const bytes = Buffer.alloc(4);
    bytes.writeUInt32BE(value);
    return bytes;
}

function uint16(value) {
    const bytes = Buffer.alloc(2);
    bytes.writeUInt16BE(value);
    return bytes;
}

function chunk(name, data = Buffer.alloc(0)) {
    const content = Buffer.concat([Buffer.from(name, "ascii"), data]);
    return Buffer.concat([uint32(data.length), content, uint32(crc32(content))]);
}

function encodeFrame(rgba, width, height) {
    const stride = width * 4;
    const filtered = Buffer.alloc((stride + 1) * height);
    for (let row = 0; row < height; row++) {
        const source = row * stride;
        const destination = row * (stride + 1);
        filtered[destination] = 1; // PNG Sub filter.
        for (let column = 0; column < stride; column++) {
            const previous = column < 4 ? 0 : rgba[source + column - 4];
            filtered[destination + 1 + column] = rgba[source + column] - previous;
        }
    }
    return deflateSync(filtered);
}

async function render(name) {
    const data = (await readAsset(`${name}.json`)).toString("utf8");
    const composition = JSON.parse(data);
    const width = composition.w * 2;
    const height = composition.h * 2;
    const frameDelay = Math.round(1000 / composition.fr);
    const player = new DotLottie({
        data,
        canvas: { width, height },
        autoplay: false,
        renderConfig: { autoResize: false }
    });

    try {
        if (!player.isLoaded) {
            await new Promise((resolve, reject) => {
                player.addEventListener("load", resolve);
                player.addEventListener("loadError", reject);
            });
        }
        const frameCount = Math.ceil(player.totalFrames);
        if (frameCount < 1) throw new Error(`Animation ohne Frames: ${name}`);

        const dimensions = Buffer.concat([uint32(width), uint32(height)]);
        const header = chunk("IHDR", Buffer.concat([dimensions, Buffer.from([8, 6, 0, 0, 0])]));
        const animation = [pngSignature, header, chunk("acTL", Buffer.concat([uint32(frameCount), uint32(1)]))];

        let sequence = 0;
        let frameData;
        for (let frame = 0; frame < frameCount; frame++) {
            player.setFrame(frame);
            const pixels = player.buffer;
            if (pixels?.length !== width * height * 4) throw new Error(`Ungültiger Frame: ${name} #${frame}`);

            frameData = encodeFrame(pixels, width, height);
            animation.push(chunk("fcTL", Buffer.concat([
                uint32(sequence++), dimensions, uint32(0), uint32(0),
                uint16(frameDelay), uint16(1000), Buffer.from([0, 0])
            ])));
            animation.push(frame === 0
                ? chunk("IDAT", frameData)
                : chunk("fdAT", Buffer.concat([uint32(sequence++), frameData])));
        }
        animation.push(chunk("IEND"));
        await writeFile(new URL(`${name}.apng`, assets), Buffer.concat(animation));
        await writeFile(new URL(`${name}.png`, assets), Buffer.concat([
            pngSignature, header, chunk("IDAT", frameData), chunk("IEND")
        ]));
        console.log(`${name}: ${frameCount} Frames, ${width} × ${height} px`);
    } finally {
        player.destroy();
    }
}

await render("daylight");
await render("celebration");
