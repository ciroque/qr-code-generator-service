defmodule QrCodeGenSvc.Render.Path do
  @moduledoc """
  Builds SVG path data for the shapes the renderers draw, in module units.

  Every shape is drawn clockwise, so a path holding many of them can use
  the default nonzero fill rule and overlapping shapes merge.
  """

  @typedoc "Corner radii: top left, top right, bottom right, bottom left."
  @type radii :: {number(), number(), number(), number()}

  @doc "A rectangle with each corner rounded by its own radius (0 for square)."
  @spec rect(number(), number(), number(), number(), radii()) :: iodata()
  def rect(x, y, w, h, {tl, tr, br, bl}) do
    [
      ["M", num(x + tl), " ", num(y)],
      ["H", num(x + w - tr)],
      arc(tr, tr, tr),
      ["V", num(y + h - br)],
      arc(br, -br, br),
      ["H", num(x + bl)],
      arc(bl, -bl, -bl),
      ["V", num(y + tl)],
      arc(tl, tl, -tl),
      "Z"
    ]
  end

  @doc "A rectangle with all four corners rounded by `r`."
  @spec rounded_rect(number(), number(), number(), number(), number()) :: iodata()
  def rounded_rect(x, y, w, h, r), do: rect(x, y, w, h, {r, r, r, r})

  @doc "A circle centred on `{cx, cy}`."
  @spec circle(number(), number(), number()) :: iodata()
  def circle(cx, cy, r) do
    [
      ["M", num(cx - r), " ", num(cy)],
      ["a", num(r), " ", num(r), " 0 1 1 ", num(2 * r), " 0"],
      ["a", num(r), " ", num(r), " 0 1 1 ", num(-2 * r), " 0"],
      "Z"
    ]
  end

  defp arc(r, _dx, _dy) when r == 0, do: []
  defp arc(r, dx, dy), do: ["a", num(r), " ", num(r), " 0 0 1 ", num(dx), " ", num(dy)]

  @doc "Formats a number compactly: no trailing zeros, at most 3 decimals."
  @spec num(number()) :: String.t()
  def num(n) when is_integer(n), do: Integer.to_string(n)

  def num(n) when is_float(n) do
    rounded = Float.round(n, 3)

    if rounded == trunc(rounded),
      do: Integer.to_string(trunc(rounded)),
      else: :erlang.float_to_binary(rounded, [:compact, decimals: 3])
  end
end
