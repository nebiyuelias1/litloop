// Saving and sharing images drawn on a canvas, and sharing links. Shared by
// the meetup flyer (share_flyer_controller) and the club Wrapped card
// (wrapped_share_controller). Not a Stimulus controller.

export function downloadCanvas(canvas, filename) {
  const link = document.createElement("a");
  link.download = filename;
  link.href = canvas.toDataURL("image/png");
  link.click();
}

// Opens the share sheet with the image where the browser can share files;
// otherwise downloads it. Resolves to "shared", "downloaded" or "aborted".
export async function shareCanvas(canvas, filename, { title, text } = {}) {
  const blob = await new Promise((resolve) => canvas.toBlob(resolve, "image/png"));
  if (!blob) {
    downloadCanvas(canvas, filename);
    return "downloaded";
  }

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

  downloadCanvas(canvas, filename);
  return "downloaded";
}

// Shares a link, or copies it where sharing isn't available. Resolves to
// "shared", "copied" or "aborted"; rejects when both fail.
export async function shareOrCopyUrl(url, title) {
  try {
    if (navigator.share) {
      await navigator.share({ title, url });
      return "shared";
    }
  } catch (error) {
    if (error?.name === "AbortError") return "aborted";
    throw error;
  }

  await navigator.clipboard.writeText(url);
  return "copied";
}
