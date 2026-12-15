defmodule QrCodeGenSvc.RenderTest do
  use ExUnit.Case, async: true

  alias QrCodeGenSvc.{Encoder, Scanner}
  alias QrCodeGenSvc.Render.{Png, Svg}

  setup do
    {:ok, matrix} = Encoder.encode("hello", :quartile)
    %{matrix: matrix}
  end

  describe "SVG" do
    test "is 10px a module with a 4-module quiet zone", %{matrix: matrix} do
      svg = Svg.render(matrix)
      pixels = (matrix.size + 8) * 10

      assert svg =~ ~r/\A<svg width="#{pixels}" height="#{pixels}" viewBox="0 0 29 29"/
    end

    test "draws the modules as one path", %{matrix: matrix} do
      svg = Svg.render(matrix)
      assert length(Regex.scan(~r/<path /, svg)) == 1
    end
  end

  describe "PNG" do
    test "is a greyscale image the same size as the SVG", %{matrix: matrix} do
      pixels = (matrix.size + 8) * 10

      assert <<137, "PNG", 13, 10, 26, 10, _len::32, "IHDR", ^pixels::32, ^pixels::32, 8, 0,
               _::binary>> = Png.render(matrix)
    end
  end

  describe "scanning" do
    @describetag :scan

    for data <- ["hello", "https://example.com/a?b=c&d=e", String.duplicate("long data ", 150)] do
      test "the SVG and PNG decode to #{inspect(String.slice(data, 0, 20))}" do
        data = unquote(data)
        {:ok, matrix} = Encoder.encode(data, :quartile)

        assert Scanner.decode(Svg.render(matrix)) == {:ok, data}
        assert Scanner.decode(Png.render(matrix)) == {:ok, data}
      end
    end
  end
end
