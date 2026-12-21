import {
  isHotwireNativeApp,
  requestNativeShare,
  sendNativeShare,
  supportsNativeShare,
} from "controllers/bridge/share_controller";

// Saving and sharing images drawn on a canvas, and sharing links, for the club
// Wrapped card (wrapped_share_controller). Not a Stimulus controller.
//
// The apps can't download data: links, and older Android builds crash on them,
// so inside an app images only ever go through the native share bridge. Builds
// without it reject.

// Saves the image. Resolves to "saved" (by the app; "shared" if it opened the
// share sheet instead) or "downloaded" (by the browser).
export async function saveCanvas(canvas, filename, { title, text } = {}) {
  if (isHotwireNativeApp()) return sendImage("save", canvas, filename, { title, text });

  return downloadCanvas(canvas, filename);
}

// Opens the share sheet with the image; browsers that can't share files
// download it. Resolves to "shared", "downloaded" or "aborted".
export async function shareCanvas(canvas, filename, { title, text } = {}) {
  if (isHotwireNativeApp()) return sendImage("image", canvas, filename, { title, text });

  const blob = await new Promise((resolve) => canvas.toBlob(resolve, "image/png"));
  if (!blob) return downloadCanvas(canvas, filename);

  const file = new File([blob], filename, { type: "image/png" });
  if (navigator.canShare && navigator.canShare({ files: [file] })) {
    try {
      await navigator.share({ files: [file], title, text });
      return "shared";
    } catch (error) {
      if (error?.name === "AbortError") return "aborted";
      console.error("Failed to share image:", error);
    }
  }

  return downloadCanvas(canvas, filename);
}

// Shares a link, or copies it where sharing isn't available. Resolves to
// "shared", "copied" or "aborted"; rejects when both fail.
export async function shareOrCopyUrl(url, title) {
  if (sendNativeShare("link", { title, url })) return "shared";

  if (navigator.share) {
    try {
      await navigator.share({ title, url });
      return "shared";
    } catch (error) {
      if (error?.name === "AbortError") return "aborted";
      console.error("Failed to share link:", error);
    }
  }

  await navigator.clipboard.writeText(url);
  return "copied";
}

function downloadCanvas(canvas, filename) {
  const link = document.createElement("a");
  link.download = filename;
  link.href = canvas.toDataURL("image/png");
  link.click();
  return "downloaded";
}

async function sendImage(event, canvas, filename, { title, text }) {
  if (!supportsNativeShare()) throw new Error("This app build can't share images");

  const image = canvas.toDataURL("image/png").split(",")[1];
  if (!image) throw new Error("The image is empty");

  const status = await requestNativeShare(event, { image, filename, title, text });
  if (status !== "saved" && status !== "shared") throw new Error(`Native image ${event} ${status}`);
  return status;
}
