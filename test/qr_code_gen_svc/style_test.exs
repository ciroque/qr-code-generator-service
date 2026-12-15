defmodule QrCodeGenSvc.StyleTest do
  use ExUnit.Case, async: true

  alias QrCodeGenSvc.Style

  test "no style, or an empty one, is the default" do
    assert {:ok, %Style{} = style} = Style.validate(nil)
    assert Style.default?(style)
    assert {:ok, %Style{shape: :square}} = Style.validate(%{})
  end

  test "accepts each shape by name" do
    for shape <- ~w(square dots rounded connected) do
      assert {:ok, %Style{shape: atom}} = Style.validate(%{"shape" => shape})
      assert Atom.to_string(atom) == shape
    end
  end

  test "rejects an unknown shape without creating atoms" do
    assert {:error, "style.shape must be one of: square, dots, rounded, connected"} =
             Style.validate(%{"shape" => "hexagon-#{System.unique_integer()}"})
  end

  test "accepts each eye style by name" do
    for eyes <- ~w(square rounded circle) do
      assert {:ok, %Style{eyes: atom}} = Style.validate(%{"eyes" => eyes})
      assert Atom.to_string(atom) == eyes
    end

    assert {:error, "style.eyes must be one of: square, rounded, circle"} =
             Style.validate(%{"eyes" => "star"})
  end

  test "rejects unknown fields and non-objects" do
    assert {:error, "unknown style field: colour"} = Style.validate(%{"colour" => "red"})
    assert {:error, "style must be an object"} = Style.validate("dots")
  end
end
