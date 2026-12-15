defmodule QrCodeGenSvc.GeneratorTest do
  use ExUnit.Case, async: true

  alias QrCodeGenSvc.Generator

  for data <- ["text", 42, 4.2, :atom, ~c"charlist", [1, 2], %{"k" => "v"}, {:a, :b}] do
    test "renders an SVG for #{inspect(data)}" do
      assert {:ok, svg} = Generator.generate_qr_code(unquote(Macro.escape(data)))
      assert svg =~ "<svg"
    end
  end

  test "renders a PNG when asked" do
    assert {:ok, <<0x89, "PNG", _::binary>>} = Generator.generate_qr_code("hello", :png)
  end

  test "renders an SVG by default" do
    assert {:ok, "<svg" <> _} = Generator.generate_qr_code("hello")
  end

  test "refuses data over the size limit without encoding it" do
    assert {:error, {:too_large, 1663}} =
             Generator.generate_qr_code(String.duplicate("x", Generator.max_bytes() + 1))
  end

  test "counts bytes, not characters" do
    # 832 two-byte characters = 1664 bytes
    assert {:error, {:too_large, _}} = Generator.generate_qr_code(String.duplicate("é", 832))
  end

  test "a style other than the default needs SVG" do
    style = %QrCodeGenSvc.Style{shape: :dots}
    assert {:error, :style_needs_svg} = Generator.generate_qr_code("hello", :png, style: style)
    assert {:ok, "<svg" <> _} = Generator.generate_qr_code("hello", :svg, style: style)
  end

  test "a caption takes the style's colours, the first of a gradient" do
    style = %QrCodeGenSvc.Style{gradient: ["#1a237e", "#880e4f"], background: "#fff8e1"}
    assert {:ok, svg} = Generator.generate_qr_code("hello", :svg, caption: "Hi", style: style)
    assert svg =~ ~s( fill="#1a237e" text-anchor)
    assert svg =~ ~s(<rect width="100%" height="100%" fill="#fff8e1"/>)
  end
end
