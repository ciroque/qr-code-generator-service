defmodule QrCodeGenSvc.RenderTest do
  use ExUnit.Case, async: true

  alias QrCodeGenSvc.{Encoder, Matrix, Scanner, Style}
  alias QrCodeGenSvc.Render.{Path, Shape}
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

  describe "shapes" do
    test "every shape is a strategy implementing Render.Shape" do
      for name <- Shape.names() do
        module = Shape.module(name)
        assert Code.ensure_loaded?(module)

        assert QrCodeGenSvc.Render.Shape in Keyword.get(
                 module.__info__(:attributes),
                 :behaviour,
                 []
               )
      end
    end

    test "connected rounds only the corners with no dark neighbour" do
      # A horizontal pair: the left module rounds its left corners, the
      # right one its right corners, and they join flat in the middle.
      dark? = fn x, y -> y == 0 and x in [0, 1] end
      path = IO.iodata_to_binary(Shape.module(:connected).path([{0, 0}, {1, 0}], dark?))

      assert path ==
               IO.iodata_to_binary([
                 Path.rect(0, 0, 1, 1, {0.5, 0, 0, 0.5}),
                 Path.rect(1, 0, 1, 1, {0, 0.5, 0.5, 0})
               ])
    end

    test "a lone connected module is a circle-like round square" do
      path =
        IO.iodata_to_binary(
          Shape.module(:connected).path([{3, 3}], fn x, y -> {x, y} == {3, 3} end)
        )

      assert path == IO.iodata_to_binary(Path.rounded_rect(3, 3, 1, 1, 0.5))
    end

    test "finder patterns stay square whatever the shape", %{matrix: matrix} do
      svg = Svg.render(matrix, %Style{shape: :dots})
      # The top-left finder's corner module is drawn as a unit square.
      assert svg =~ "M0 0h1v1h-1Z"
      refute svg =~ ~r/M0\.05 0\.5a/
      assert Matrix.in_finder?(matrix, 0, 0)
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

    for shape <- Shape.names() do
      test "#{shape} modules scan, short and long" do
        for data <- ["hello", String.duplicate("long data ", 150)] do
          {:ok, matrix} = Encoder.encode(data, :quartile)
          svg = Svg.render(matrix, %Style{shape: unquote(shape)})
          assert Scanner.decode(svg) == {:ok, data}
        end
      end
    end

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
