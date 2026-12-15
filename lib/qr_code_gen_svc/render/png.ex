defmodule QrCodeGenSvc.Render.Png do
  @moduledoc """
  Draws a `QrCodeGenSvc.Matrix` as a PNG: square modules, black on white,
  at the same size as the SVG.

  An 8-bit greyscale image, written directly: one filter byte and a row of
  pixels per scanline, zlib-compressed into a single IDAT chunk.
  """

  alias QrCodeGenSvc.{Matrix, Render.Svg}

  @signature <<137, 80, 78, 71, 13, 10, 26, 10>>
  @dark 0
  @light 255

  @spec render(Matrix.t()) :: binary()
  def render(%Matrix{size: size} = matrix) do
    scale = Svg.scale()
    quiet = Svg.quiet_zone()
    pixels = (size + 2 * quiet) * scale

    scanlines =
      for y <- -quiet..(size + quiet - 1) do
        line = [0 | for(x <- -quiet..(size + quiet - 1), do: pixel(matrix, x, y, scale))]
        List.duplicate(line, scale)
      end

    IO.iodata_to_binary([
      @signature,
      chunk("IHDR", <<pixels::32, pixels::32, 8, 0, 0, 0, 0>>),
      chunk("IDAT", :zlib.compress(scanlines)),
      chunk("IEND", "")
    ])
  end

  defp pixel(matrix, x, y, scale) do
    value = if Matrix.dark?(matrix, x, y), do: @dark, else: @light
    :binary.copy(<<value>>, scale)
  end

  defp chunk(type, data) do
    <<byte_size(data)::32, type::binary, data::binary, :erlang.crc32([type, data])::32>>
  end
end
