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

  describe "layout_width/3" do
    test "is a narrow font's own width in a PNG it fully covers" do
      oswald = Font.get!(:oswald)
      assert Font.layout_width(oswald, "Scan for the menu, café", :png) == oswald.em_width
    end

    test "is DejaVu Sans's width where something wider may draw the text" do
      sans = Font.default().em_width

      for name <- [:inter, :oswald, :pacifico] do
        font = Font.get!(name)
        # An SVG viewer may not have the font.
        assert {name, Font.layout_width(font, "Scan me", :svg)} == {name, sans}
        # Greek isn't in its list, so a PNG may fall back to DejaVu Sans.
        assert {name, Font.layout_width(font, "Scan me Ω", :png)} == {name, sans}
      end
    end

    test "is a wide font's own width, whatever the text" do
      for name <- [:sans, :serif, :mono], format <- [:svg, :png] do
        font = Font.get!(name)
        assert Font.layout_width(font, "Ωμέγα", format) == font.em_width
      end
    end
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
