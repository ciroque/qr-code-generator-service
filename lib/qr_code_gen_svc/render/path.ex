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

  # Templates: the shapes draw the same outline in every module, so they
  # build it once, at compile time, and place it per module with integer
  # formatting only. A coordinate in a template is the module's x or y,
  # plus a whole number, plus a fixed decimal tail such as ".05"; placing
  # it writes exactly what `num/1` would for the sum.

  @typedoc "Path data for a shape in one module, wherever the module is: see `place/3`."
  @type template :: [binary() | {:x | :y, 0 | 1, binary()}]

  @doc "`rect(x, y, 1, 1, radii)` as a template."
  @spec cell_rect(radii()) :: template()
  def cell_rect(radii), do: rect_template(radii)

  @doc "`circle(x + 0.5, y + 0.5, r)` as a template."
  @spec cell_circle(number()) :: template()
  def cell_circle(r) do
    compile([
      "M",
      coord(:x, 0.5 - r),
      " ",
      coord(:y, 0.5),
      "a#{num(r)} #{num(r)} 0 1 1 #{num(2 * r)} 0",
      "a#{num(r)} #{num(r)} 0 1 1 #{num(-2 * r)} 0",
      "Z"
    ])
  end

  @doc "The path data of `template` in the module at integer `{x, y}`."
  @spec place(template(), integer(), integer()) :: iodata()
  def place(template, x, y) do
    xs = {Integer.to_string(x), Integer.to_string(x + 1)}
    ys = {Integer.to_string(y), Integer.to_string(y + 1)}

    Enum.map(template, fn
      part when is_binary(part) -> part
      {:x, whole, tail} -> [elem(xs, whole), tail]
      {:y, whole, tail} -> [elem(ys, whole), tail]
    end)
  end

  defp rect_template({tl, tr, br, bl}) do
    compile([
      "M",
      coord(:x, tl),
      " ",
      coord(:y, 0),
      "H",
      coord(:x, 1 - tr),
      arc(tr, tr, tr),
      "V",
      coord(:y, 1 - br),
      arc(br, -br, br),
      "H",
      coord(:x, bl),
      arc(bl, -bl, -bl),
      "V",
      coord(:y, tl),
      arc(tl, tl, -tl),
      "Z"
    ])
  end

  # An offset in 0..1 from the module's corner: whole part and decimal tail.
  defp coord(axis, offset) when offset >= 0 and offset <= 1 do
    whole = trunc(offset)

    case num(offset - whole) do
      "0" -> {axis, whole, ""}
      "0" <> tail -> {axis, whole, tail}
    end
  end

  # Flattens to a list of binaries and coordinates, joining adjacent text.
  defp compile(parts) do
    parts
    |> List.flatten()
    |> Enum.chunk_by(&is_binary/1)
    |> Enum.flat_map(fn
      [part | _] = text when is_binary(part) -> [IO.iodata_to_binary(text)]
      coords -> coords
    end)
  end

  defp arc(r, _dx, _dy) when r == 0, do: []
  defp arc(r, dx, dy), do: ["a", num(r), " ", num(r), " 0 0 1 ", num(dx), " ", num(dy)]

  @doc "Formats a number compactly: no trailing zeros, at most 3 decimals."
  @spec num(number()) :: String.t()
  def num(n) when is_integer(n), do: Integer.to_string(n)

  # float_to_binary rounds to 3 decimals itself and is ~30x faster than
  # Float.round, which mattered: shapes call this for every module.
  def num(n) when is_float(n) do
    case :erlang.float_to_binary(n, [:compact, decimals: 3]) do
      "-0.0" ->
        "0"

      text ->
        if String.ends_with?(text, ".0"),
          do: binary_part(text, 0, byte_size(text) - 2),
          else: text
    end
  end
end
