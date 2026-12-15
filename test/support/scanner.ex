defmodule QrCodeGenSvc.Scanner do
  @moduledoc """
  Decodes rendered QR codes with real tools, to prove a style still scans:
  `rsvg-convert` rasterises SVG, `zbarimg` decodes the result, and ImageMagick
  measures pixels.

  Tests that use it are tagged `:scan`, and run only where both tools are
  installed (see `test/test_helper.exs`).
  """

  def available? do
    Enum.all?(~w(zbarimg rsvg-convert magick), &System.find_executable/1)
  end

  @doc "A PNG's height in pixels."
  def height(<<137, "PNG", 13, 10, 26, 10, _len::32, "IHDR", _w::32, h::32, _::binary>>), do: h

  @doc """
  How much ink a PNG has below row `top`: the mean darkness of that band,
  0 for blank. Uses ImageMagick.
  """
  def ink_below(png, top) do
    with_file(png, fn path ->
      {out, 0} =
        System.cmd("magick", [
          path,
          "-gravity",
          "south",
          "-crop",
          "100%x#{height(png) - top}+0+0",
          "-colorspace",
          "gray",
          "-format",
          "%[fx:1-mean]",
          "info:"
        ])

      out |> String.trim() |> String.to_float()
    end)
  end

  defp with_file(png, fun) do
    path = Path.join(System.tmp_dir!(), "qrcgs-ink-#{System.unique_integer([:positive])}.png")
    File.write!(path, png)

    try do
      fun.(path)
    after
      File.rm(path)
    end
  end

  @doc "Decodes an SVG or PNG image. Returns `{:ok, text}` or `{:error, output}`."
  def decode(image) do
    dir = Path.join(System.tmp_dir!(), "qrcgs-scan-#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)

    try do
      png = Path.join(dir, "code.png")

      case image do
        <<0x89, "PNG", _::binary>> ->
          File.write!(png, image)

        svg ->
          svg_path = Path.join(dir, "code.svg")
          File.write!(svg_path, svg)
          {_, 0} = System.cmd("rsvg-convert", ["-o", png, svg_path])
      end

      case System.cmd("zbarimg", ["--raw", "-q", "-Sdisable", "-Sqrcode.enable", png]) do
        {out, 0} -> {:ok, String.trim_trailing(out, "\n")}
        {out, _} -> {:error, out}
      end
    after
      File.rm_rf!(dir)
    end
  end
end
