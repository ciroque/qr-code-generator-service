defmodule QrCodeGenSvc.GeneratorTest do
  use ExUnit.Case, async: true

  alias QrCodeGenSvc.Generator

  for data <- ["text", 42, 4.2, :atom, ~c"charlist", [1, 2], %{"k" => "v"}, {:a, :b}] do
    test "renders an SVG for #{inspect(data)}" do
      assert {:ok, svg} = Generator.generate_qr_code(unquote(Macro.escape(data)))
      assert svg =~ "<svg"
    end
  end

  test "returns an error for data too long to encode" do
    assert {:error, _} = Generator.generate_qr_code(String.duplicate("x", 5000))
  end
end
