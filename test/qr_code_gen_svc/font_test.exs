defmodule QrCodeGenSvc.FontTest do
  use ExUnit.Case, async: true

  alias QrCodeGenSvc.Font

  test "DejaVu Sans is the default, and first" do
    assert %Font{name: :sans, family: "DejaVu Sans"} = Font.default()
    assert hd(Font.names()) == :sans
  end

  describe "validate/1" do
    test "gives the default when no font is asked for" do
      for f <- [nil, ""], do: assert({:ok, %Font{name: :sans}} = Font.validate(f))
    end

    test "takes every font by name" do
      for name <- Font.names() do
        assert {:ok, %Font{name: ^name}} = Font.validate(Atom.to_string(name))
      end
    end

    test "refuses unknown names, listing the known ones" do
      assert {:error, message} = Font.validate("Comic Sans")
      assert message == "font must be one of: sans, serif, mono, inter, oswald, pacifico"

      # Not a back door to atoms or family names.
      for f <- ["SANS", "DejaVu Sans", "Elixir.QrCodeGenSvc.Font"],
          do: assert({:error, _} = Font.validate(f))
    end

    test "refuses non-strings" do
      for f <- [1, :sans, %{"name" => "sans"}], do: assert({:error, _} = Font.validate(f))
    end
  end

  test "names the font then its generic family for SVG" do
    assert Font.css_family(Font.get!(:serif)) == "'DejaVu Serif', serif"
    assert Font.css_family(Font.get!(:pacifico)) == "'Pacifico', cursive"
  end

  test "every font file is bundled, with a licence" do
    dir = Application.app_dir(:qr_code_gen_svc, "priv/fonts")
    licences = dir |> File.ls!() |> Enum.filter(&String.starts_with?(&1, "LICENSE-"))

    for font <- Font.all() do
      assert File.regular?(Path.join(dir, font.file)), "missing #{font.file}"

      assert Enum.any?(licences, &String.contains?(font.family, licence_family(&1))),
             "no licence for #{font.family}"
    end
  end

  defp licence_family(licence), do: licence |> String.trim_leading("LICENSE-") |> Path.rootname()
end
