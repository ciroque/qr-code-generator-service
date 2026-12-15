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

  describe "colours" do
    test "default to black on white" do
      assert {:ok, %Style{color: "#000000", gradient: nil, background: "#ffffff"}} =
               Style.validate(%{})
    end

    test "accept a colour, a gradient and a background" do
      assert {:ok, %Style{color: "#1a237e", background: "#fff8e1"}} =
               Style.validate(%{"color" => "#1A237E", "background" => "#FFF8E1"})

      assert {:ok, %Style{gradient: ["#1a237e", "#880e4f"]} = style} =
               Style.validate(%{"gradient" => ["#1a237e", "#880e4f"]})

      refute Style.default?(style)
    end

    test "reject malformed colours and gradients" do
      assert {:error, "style.color must be a colour like #1a2b3c"} =
               Style.validate(%{"color" => "red"})

      assert {:error, "style.background must be a colour like #1a2b3c"} =
               Style.validate(%{"background" => "#ffff"})

      for bad <- ["#000000", ["#000000"], ["#000000", "#111111", "#222222"], %{}] do
        assert {:error, "style.gradient must be a list of two colours"} =
                 Style.validate(%{"gradient" => bad})
      end

      assert {:error, "style.gradient must be a colour like #1a2b3c"} =
               Style.validate(%{"gradient" => ["#000000", "blue"]})
    end

    test "refuse a colour and a gradient together" do
      assert {:error, "give style.color or style.gradient, not both"} =
               Style.validate(%{"color" => "#000000", "gradient" => ["#000000", "#111111"]})
    end

    test "refuse too little contrast with the background" do
      assert {:error,
              "#888888 has too little contrast with the background #ffffff (3.5:1, needs 4.5:1)"} =
               Style.validate(%{"color" => "#888888"})

      assert {:ok, _} = Style.validate(%{"color" => "#767676"})

      assert {:error, "#bbbbbb has too little contrast" <> _} =
               Style.validate(%{"gradient" => ["#000000", "#bbbbbb"]})
    end

    test "refuse a light code on a dark background" do
      assert {:error, "#ffffff must be darker than the background #000000"} =
               Style.validate(%{"color" => "#ffffff", "background" => "#000000"})
    end
  end

  test "rejects unknown fields and non-objects" do
    assert {:error, "unknown style field: colour"} = Style.validate(%{"colour" => "red"})
    assert {:error, "style must be an object"} = Style.validate("dots")
  end
end
