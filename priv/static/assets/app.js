// The QR code form: posts to the API and shows the image it returns.
// No inline script or markup injection: everything is set with
// textContent and the image is shown from a blob: URL in an <img>, where
// an SVG cannot run scripts.
(() => {
  "use strict";

  const MAX_BYTES = 1663;
  const encoder = new TextEncoder();

  const $ = (id) => document.getElementById(id);
  const form = $("qr-form");
  const data = $("data");
  const caption = $("caption");
  const count = $("data-count");
  const submit = $("submit");
  const error = $("error");
  const result = $("result");
  const image = $("qr-image");
  const download = $("download");

  let objectUrl = null;

  const format = () => form.elements.format.value;

  function updateForm() {
    const bytes = encoder.encode(data.value).length;
    count.textContent = bytes;
    count.parentElement.classList.toggle("over", bytes > MAX_BYTES);
    caption.disabled = format() === "png";
    submit.disabled = data.value.trim() === "" || bytes > MAX_BYTES;
  }

  function showError(message) {
    error.textContent = message;
    error.hidden = false;
  }

  async function errorMessage(response) {
    if (response.status === 429) {
      const wait = response.headers.get("retry-after");
      return wait
        ? `Too many requests. Try again in ${wait} seconds.`
        : "Too many requests. Try again in a minute.";
    }
    const type = response.headers.get("content-type") || "";
    if (type.includes("application/json")) {
      try {
        const body = await response.json();
        if (body && typeof body.error === "string") return body.error;
      } catch (_) { /* fall through */ }
    }
    return `Something went wrong (${response.status}).`;
  }

  async function create(event) {
    event.preventDefault();
    error.hidden = true;
    submit.disabled = true;

    const fmt = format();
    const body = { data: data.value, format: fmt };
    if (fmt === "svg" && caption.value.trim() !== "") body.caption = caption.value;

    try {
      const response = await fetch("/api/qr-code", {
        method: "POST",
        headers: {
          "content-type": "application/json",
          accept: fmt === "png" ? "image/png" : "image/svg+xml",
        },
        body: JSON.stringify(body),
      });

      if (!response.ok) {
        showError(await errorMessage(response));
        return;
      }

      const blob = await response.blob();
      if (objectUrl) URL.revokeObjectURL(objectUrl);
      objectUrl = URL.createObjectURL(blob);
      image.src = objectUrl;
      download.href = objectUrl;
      download.download = `qr-code.${fmt}`;
      result.hidden = false;
    } catch (_) {
      showError("Couldn't reach the service. Check your connection and try again.");
    } finally {
      updateForm();
    }
  }

  async function showVersion() {
    try {
      const response = await fetch("/api/qr-code", { headers: { accept: "application/json" } });
      const body = await response.json();
      if (typeof body.version === "string") $("version").textContent = `Version ${body.version}.`;
    } catch (_) { /* the version is a nicety */ }
  }

  $("data-max").textContent = MAX_BYTES;
  form.addEventListener("submit", create);
  form.addEventListener("input", updateForm);
  form.addEventListener("change", updateForm);
  updateForm();
  showVersion();
})();
