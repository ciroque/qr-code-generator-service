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

    test "draws the data modules as one path and the eyes as another", %{matrix: matrix} do
      svg = Svg.render(matrix)
      assert length(Regex.scan(~r/<path /, svg)) == 2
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

    test "the shape draws data modules only, never the finder patterns", %{matrix: matrix} do
      svg = Svg.render(matrix, %Style{shape: :dots})
      [data_path] = Regex.run(~r/<path d="([^"]*)"/, svg, capture: :all_but_first)
      dots = length(Regex.scan(~r/M/, data_path))

      finder_cells =
        Enum.count(Matrix.dark_cells(matrix), fn {x, y} -> Matrix.in_finder?(matrix, x, y) end)

      assert dots == length(Matrix.dark_cells(matrix)) - finder_cells
    end
  end

  describe "eyes" do
    test "are drawn as one even-odd path of three shapes each", %{matrix: matrix} do
      for eyes <- QrCodeGenSvc.Render.Eyes.names() do
        svg = Svg.render(matrix, %Style{eyes: eyes})

        [eye_path] =
          Regex.run(~r/<path fill-rule="evenodd" d="([^"]*)"/, svg, capture: :all_but_first)

        assert length(Regex.scan(~r/M/, eye_path)) == 9
      end
    end

    test "square eyes cover the finder patterns' 7x7 squares", %{matrix: matrix} do
      svg = Svg.render(matrix)
      far = matrix.size - 7
      assert svg =~ "M0 0H7V7H0V0Z"
      assert svg =~ "M#{far} 0H#{far + 7}V7H#{far}V0Z"
      assert svg =~ "M0 #{far}H7V#{far + 7}H0V#{far}Z"
    end
  end

  describe "colours" do
    test "paint the modules, eyes and background", %{matrix: matrix} do
      svg = Svg.render(matrix, %Style{color: "#1a237e", background: "#fff8e1"})

      assert svg =~ ~s(fill="#fff8e1")
      assert svg =~ ~s(fill="#1a237e")
      refute svg =~ "<defs>"
    end

    test "a gradient is one definition shared by modules and eyes", %{matrix: matrix} do
      svg = Svg.render(matrix, %Style{gradient: ["#1a237e", "#880e4f"]})

      assert svg =~
               ~s(<linearGradient id="qrcgs-fill-1a237e-880e4f" gradientUnits="userSpaceOnUse")

      assert svg =~ ~s(x2="#{matrix.size}" y2="#{matrix.size}")
      assert svg =~ ~s|fill="url(#qrcgs-fill-1a237e-880e4f)"|
    end
  end

  describe "PNG" do
    test "is the SVG rasterised, at the same pixel size", %{matrix: matrix} do
      pixels = (matrix.size + 8) * 10

      assert {:ok,
              <<137, "PNG", 13, 10, 26, 10, _len::32, "IHDR", ^pixels::32, ^pixels::32,
                _::binary>>} =
               Png.render(Svg.render(matrix))
    end

    test "renders a logo's inline image", %{matrix: matrix} do
      {:ok, logo} =
        QrCodeGenSvc.Render.Logo.validate(
          Base.encode64(File.read!("test/support/fixtures/logo.png"))
        )

      assert {:ok, <<137, "PNG", _::binary>>} = Png.render(Svg.render(matrix, %Style{logo: logo}))
    end

    test "refuses an SVG that references anything but an inline PNG or JPEG" do
      for href <- [
            "../secret.png",
            "/etc/passwd",
            "file:///etc/passwd",
            "http://169.254.169.254/latest",
            "data:image/svg+xml;base64,PHN2Zy8+",
            "#fragment"
          ] do
        for attr <- ["href", "xlink:href", "HREF"] do
          svg = ~s(<svg xmlns="http://www.w3.org/2000/svg"><image #{attr}="#{href}"/></svg>)
          assert Png.render(svg) == {:error, :external_reference}, "#{attr}=#{href}"
        end
      end

      svg = ~s(<svg xmlns="http://www.w3.org/2000/svg"><image href='/etc/passwd'/></svg>)
      assert Png.render(svg) == {:error, :external_reference}

      # Entities decode inside attribute values, so they must not slip past.
      for svg <- [
            ~s(<svg xmlns="http://www.w3.org/2000/svg"><image href="&#46;&#46;/secret.png"/></svg>),
            ~s(<!DOCTYPE svg [<!ENTITY p "/etc/passwd">]><svg xmlns="http://www.w3.org/2000/svg"><image href="&p;"/></svg>)
          ] do
        assert Png.render(svg) == {:error, :external_reference}
      end
    end
  end

  describe "scanning" do
    @describetag :scan

    for eyes <- QrCodeGenSvc.Render.Eyes.names() do
      test "#{eyes} eyes scan with each shape" do
        for shape <- Shape.names(), data <- ["hello", "https://example.com/#{unquote(eyes)}"] do
          {:ok, matrix} = Encoder.encode(data, :quartile)
          svg = Svg.render(matrix, %Style{shape: shape, eyes: unquote(eyes)})
          assert {shape, Scanner.decode(svg)} == {shape, {:ok, data}}
        end
      end
    end

    test "every style scans as PNG too" do
      {:ok, logo} =
        QrCodeGenSvc.Render.Logo.validate(
          Base.encode64(File.read!("test/support/fixtures/logo.png"))
        )

      data = "https://example.com/png"

      for shape <- Shape.names(), eyes <- QrCodeGenSvc.Render.Eyes.names() do
        style = %Style{
          shape: shape,
          eyes: eyes,
          gradient: ["#1a237e", "#880e4f"],
          background: "#fff8e1",
          logo: logo
        }

        {:ok, png} =
          QrCodeGenSvc.Generator.generate_qr_code(data, :png, style: style, caption: "Scan me")

        assert {shape, eyes, Scanner.decode(png)} == {shape, eyes, {:ok, data}}
      end
    end

    test "a PNG caption is drawn, with the bundled font" do
      {:ok, with_caption} =
        QrCodeGenSvc.Generator.generate_qr_code("hello", :png, caption: "Scan me")

      {:ok, without} = QrCodeGenSvc.Generator.generate_qr_code("hello", :png)

      # The caption band is the part of the image below the code.
      assert Scanner.ink_below(with_caption, Scanner.height(without)) > 0.01
    end

    test "every font draws its caption, and the code still scans" do
      {:ok, without} = QrCodeGenSvc.Generator.generate_qr_code("hello", :png)

      for font <- QrCodeGenSvc.Font.all() do
        {:ok, png} =
          QrCodeGenSvc.Generator.generate_qr_code("hello", :png, caption: "Scan me", font: font)

        assert {font.name, Scanner.ink_below(png, Scanner.height(without)) > 0.01} ==
                 {font.name, true}

        assert {font.name, Scanner.decode(png)} == {font.name, {:ok, "hello"}}
      end
    end

    test "every font's file is found by its family name" do
      # The same font and measurements under a family no file has: resvg
      # falls back to DejaVu Sans. If the real family drew the same, its
      # file's name didn't match and it fell back too.
      for font <- QrCodeGenSvc.Font.all(), font.name != :sans do
        render = fn font ->
          {:ok, png} =
            QrCodeGenSvc.Generator.generate_qr_code("hello", :png, caption: "Scan me", font: font)

          png
        end

        refute {font.name, render.(font)} ==
                 {font.name, render.(%{font | family: "No Such Font"})}
      end
    end

    test "colours and gradients scan" do
      data = "https://example.com/colours"
      {:ok, matrix} = Encoder.encode(data, :quartile)

      for style <- [
            %Style{color: "#1a237e", background: "#fff8e1"},
            %Style{gradient: ["#1a237e", "#880e4f"], shape: :connected, eyes: :rounded},
            %Style{
              gradient: ["#004d40", "#4a148c"],
              background: "#e0f7fa",
              shape: :dots,
              eyes: :circle
            }
          ] do
        assert {style, Scanner.decode(Svg.render(matrix, style))} == {style, {:ok, data}}
      end
    end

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

        svg = Svg.render(matrix)
        {:ok, png} = Png.render(svg)

        assert Scanner.decode(svg) == {:ok, data}
        assert Scanner.decode(png) == {:ok, data}
      end
    end
  end
end
