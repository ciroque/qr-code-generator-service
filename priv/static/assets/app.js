// The QR code form: posts to the API and shows the image it returns.
// No inline script or markup injection: everything is set with
// textContent and the image is shown from a blob: URL in an <img>, where
// an SVG cannot run scripts.
(() => {
  "use strict";

  const MAX_BYTES = 1663;
  // A logo uses the highest error correction, which holds less.
  const MAX_BYTES_WITH_LOGO = 1273;
  const MAX_LOGO_BYTES = 64 * 1024;
  const LOGO_TYPES = ["image/png", "image/jpeg"];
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
  const gradient = $("gradient");
  const color2 = $("color2");
  const logo = $("logo");
  const logoClear = $("logo-clear");

  let objectUrl = null;
  let logoBase64 = null;

  const format = () => form.elements.format.value;

  const maxBytes = () => (logoBase64 ? MAX_BYTES_WITH_LOGO : MAX_BYTES);

  // The download's name: the caption, when there is one, made safe for
  // every desktop file system (no path separators, reserved characters,
  // control characters or trailing dots), else "qr-code".
  function fileName(text, fmt) {
    const cleaned = text
      .normalize("NFC")
      .replace(/[\u0000-\u001f\u007f<>:"/\\|?*]+/g, "-")
      .replace(/\s+/g, " ");
    // Cut by code point, so an emoji is never split, then trim the ends.
    const base = Array.from(cleaned).slice(0, 100).join("")
      .replace(/^[\s.-]+|[\s.-]+$/g, "");
    return `${base || "qr-code"}.${fmt}`;
  }

  function updateForm() {
    const bytes = encoder.encode(data.value).length;
    const max = maxBytes();
    count.textContent = bytes;
    $("data-max").textContent = max;
    count.parentElement.classList.toggle("over", bytes > max);
    color2.disabled = !gradient.checked;
    logoClear.hidden = logoBase64 === null;
    submit.disabled = data.value.trim() === "" || bytes > max;
  }

  function clearLogo() {
    logo.value = "";
    logoBase64 = null;
    updateForm();
  }

  // Reads the chosen file as base64, after checking its type and size here
  // so a wrong file is refused before it is sent. The server checks again.
  function readLogo() {
    error.hidden = true;
    const file = logo.files && logo.files[0];
    if (!file) return clearLogo();

    if (!LOGO_TYPES.includes(file.type)) {
      clearLogo();
      return showError("The logo must be a PNG or JPEG image.");
    }
    if (file.size > MAX_LOGO_BYTES) {
      clearLogo();
      return showError("The logo must be 64 KiB or smaller.");
    }

    const reader = new FileReader();
    reader.addEventListener("load", () => {
      // A data: URL; the base64 is everything after the comma.
      logoBase64 = String(reader.result).split(",", 2)[1] || null;
      updateForm();
    });
    reader.addEventListener("error", () => {
      clearLogo();
      showError("Couldn't read the logo file.");
    });
    reader.readAsDataURL(file);
  }

  function style() {
    const value = (id) => $(id).value;
    const chosen = { shape: value("shape"), eyes: value("eyes"), background: value("background") };
    if (gradient.checked) chosen.gradient = [value("color"), value("color2")];
    else chosen.color = value("color");
    if (logoBase64) chosen.logo = logoBase64;
    return chosen;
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
    // Taken now, so the name matches the image even if the field changes.
    const name = fileName(caption.value, fmt);
    if (caption.value.trim() !== "") {
      body.caption = caption.value;
      body.font = $("font").value;
    }
    body.style = style();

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
      download.download = name;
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

  // An Easter egg: at night (dark mode) the sign is unlit until somebody
  // clicks it, then it flickers on like a warming neon tube. Click again
  // to switch it off. The CSS does the rest; light mode ignores the class.
  $("sign").addEventListener("click", () => {
    document.querySelector(".marquee").classList.toggle("lit");
  });

  form.addEventListener("submit", create);
  logo.addEventListener("change", readLogo);
  logoClear.addEventListener("click", clearLogo);
  form.addEventListener("input", updateForm);
  form.addEventListener("change", updateForm);
  updateForm();
  showVersion();
})();
