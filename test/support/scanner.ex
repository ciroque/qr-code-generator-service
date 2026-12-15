defmodule QrCodeGenSvc.Scanner do
  @moduledoc """
  Decodes rendered QR codes with real tools, to prove a style still scans:
  `rsvg-convert` rasterises SVG and `zbarimg` decodes the result.

  Tests that use it are tagged `:scan`, and run only where both tools are
  installed (see `test/test_helper.exs`).
  """

  def available? do
    System.find_executable("zbarimg") != nil and System.find_executable("rsvg-convert") != nil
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
