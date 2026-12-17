defmodule QrCodeGenSvc.LogoTest do
  use ExUnit.Case, async: true

  alias QrCodeGenSvc.{Encoder, Generator, Scanner, Style}
  alias QrCodeGenSvc.Render.{Logo, Svg}

  @png File.read!("test/support/fixtures/logo.png")
  @jpeg File.read!("test/support/fixtures/logo.jpg")

  describe "validate/1" do
    test "accepts a base64 PNG or JPEG" do
      assert {:ok, %Logo{mime: "image/png"}} = Logo.validate(Base.encode64(@png))
      assert {:ok, %Logo{mime: "image/jpeg"}} = Logo.validate(Base.encode64(@jpeg))
    end

    test "refuses SVG and other formats by their bytes, whatever they claim" do
      svg = ~s{<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>}

      for image <- [svg, "GIF89a" <> "rest", "not an image"] do
        assert {:error, "style.logo must be a PNG or JPEG image"} =
                 Logo.validate(Base.encode64(image))
      end
    end

    test "refuses what isn't base64, or isn't a string" do
      assert {:error, "style.logo must be a base64-encoded PNG or JPEG"} =
               Logo.validate("not base64!")

      assert {:error, "style.logo must be a base64-encoded PNG or JPEG"} =
               Logo.validate(%{"a" => 1})
    end

    test "refuses a logo over 64 KiB, before decoding it" do
      big = @png <> :binary.copy(<<0>>, Logo.max_bytes())
      assert {:error, "style.logo is larger than 64 KiB"} = Logo.validate(Base.encode64(big))

      at_limit = @png <> :binary.copy(<<0>>, Logo.max_bytes() - byte_size(@png))
      assert {:ok, _} = Logo.validate(Base.encode64(at_limit))
    end

    test "is taken through the style" do
      assert {:ok, %Style{logo: %Logo{}} = style} =
               Style.validate(%{"logo" => Base.encode64(@png)})

      refute Style.default?(style)
    end
  end

  describe "area/1" do
    test "is a centred odd square about a fifth of the code, at least 5 modules" do
      assert Logo.area(21) == {8, 5}
      assert Logo.area(57) == {23, 11}
      assert Logo.area(177) == {71, 35}

      for size <- 21..177//4 do
        {first, side} = Logo.area(size)
        assert rem(side, 2) == 1
        assert first * 2 + side == size
      end
    end
  end

  describe "rendering" do
    setup do
      {:ok, logo} = Logo.validate(Base.encode64(@png))
      %{style: %Style{logo: logo}}
    end

    test "embeds the image on a pad and leaves out the modules under it", %{style: style} do
      {:ok, matrix} = Encoder.encode("https://example.com", :high)
      svg = Svg.render(matrix, style)
      {first, side} = Logo.area(matrix.size)

      assert svg =~ ~s(href="data:image/png;base64,#{Base.encode64(@png)}")
      assert svg =~ ~s(<image x="#{first + 0.5}" y="#{first + 0.5}")

      [data] = Regex.run(~r/<path [^>]*\bd="([^"]*)"/, svg, capture: :all_but_first)

      # Square modules come as runs along a row: "M x yh n v1h-n Z".
      cells =
        for [x, y, n] <- Regex.scan(~r/M(\d+) (\d+)h(\d+)v1/, data, capture: :all_but_first),
            [x, y, n] = Enum.map([x, y, n], &String.to_integer/1),
            dx <- 0..(n - 1),
            do: {x + dx, y}

      assert cells != []
      refute Enum.any?(cells, &Logo.covers?({first, side}, &1))
    end

    test "uses the highest error correction, which holds less data", %{style: style} do
      assert Generator.level(style) == :high
      assert Generator.level(%Style{}) == :quartile

      too_long = String.duplicate("x", Generator.max_bytes(:high) + 1)

      assert {:error, {:too_large, 1273}} =
               Generator.generate_qr_code(too_long, :svg, style: style)
    end
  end

  describe "scanning" do
    @describetag :scan

    for {label, data} <- [
          {"the smallest code", "hi"},
          {"a URL", "https://qrcgs.stochastica.xyz/some/longer/path?q=1"},
          {"the most data a logo allows", String.duplicate("logo ", 254) <> "xxx"}
        ] do
      test "a logo still scans on #{label}, with every shape" do
        data = unquote(data)
        {:ok, logo} = Logo.validate(Base.encode64(@png))

        for shape <- QrCodeGenSvc.Render.Shape.names() do
          style = %Style{logo: logo, shape: shape, eyes: :rounded}
          assert {:ok, svg} = Generator.generate_qr_code(data, :svg, style: style)
          assert {shape, Scanner.decode(svg)} == {shape, {:ok, data}}
        end
      end
    end
  end
end
