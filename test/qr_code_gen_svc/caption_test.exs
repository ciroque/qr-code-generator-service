defmodule QrCodeGenSvc.CaptionTest do
  use ExUnit.Case, async: true

  alias QrCodeGenSvc.{Caption, Font}

  @svg ~s(<svg width="290" height="290" xmlns="http://www.w3.org/2000/svg"><rect/></svg>)
  @two_lines "Scan here for the menu and today's specials"

  defp font_size({:ok, svg}),
    do:
      Regex.run(~r/font-size="([\d.]+)"/, svg, capture: :all_but_first)
      |> hd()
      |> String.to_float()

  defp line_gap(svg) do
    [a, b | _] = Regex.scan(~r/<text x="[\d.]+" y="([\d.]+)"/, svg, capture: :all_but_first)
    String.to_float(hd(b)) - String.to_float(hd(a))
  end

  describe "validate/1" do
    test "treats missing, empty and blank captions as none" do
      for c <- [nil, "", "   "], do: assert({:ok, nil} = Caption.validate(c))
    end

    test "trims surrounding whitespace" do
      assert {:ok, "Scan me"} = Caption.validate("  Scan me ")
    end

    test "counts characters, not bytes, against the limit" do
      assert {:ok, _} = Caption.validate(String.duplicate("é", Caption.max_length()))
      assert {:error, _} = Caption.validate(String.duplicate("é", Caption.max_length() + 1))
    end

    test "refuses line breaks and control characters" do
      for c <- ["two\nlines", "tab\there", "nul\0"], do: assert({:error, _} = Caption.validate(c))
    end

    test "refuses non-strings" do
      for c <- [5, %{"a" => 1}, ["x"]], do: assert({:error, _} = Caption.validate(c))
    end
  end

  describe "add/2" do
    test "adds a band under the code and keeps the code unchanged" do
      assert {:ok, out} = Caption.add(@svg, "Scan me")

      assert out =~ ~s(width="290" height="342.2")
      assert out =~ @svg
      assert out =~ ">Scan me</text></svg>"
    end

    test "is black on white by default, and takes the code's colours" do
      assert {:ok, out} = Caption.add(@svg, "Scan me")
      assert out =~ ~s(<rect width="100%" height="100%" fill="#ffffff"/>)
      assert out =~ ~s( fill="#000000" text-anchor)

      assert {:ok, out} = Caption.add(@svg, "Scan me", color: "#1a237e", background: "#fff8e1")
      assert out =~ ~s(<rect width="100%" height="100%" fill="#fff8e1"/>)
      assert out =~ ~s( fill="#1a237e" text-anchor)
    end

    test "escapes markup in the caption" do
      assert {:ok, out} = Caption.add(@svg, ~s{<script>alert("x")</script> & 'y'})

      refute out =~ "<script>"
      lines = Regex.scan(~r/<text[^>]*>([^<]*)<\/text>/, out, capture: :all_but_first)

      assert lines |> List.flatten() |> Enum.join(" ") ==
               "&lt;script&gt;alert(&quot;x&quot;)&lt;/script&gt; &amp; &apos;y&apos;"
    end

    test "shrinks long captions and squeezes ones that still don't fit" do
      {:ok, short} = Caption.add(@svg, "Hi")
      {:ok, long} = Caption.add(@svg, String.duplicate("W", 100))

      [short_size] = Regex.run(~r/font-size="([\d.]+)"/, short, capture: :all_but_first)
      [long_size] = Regex.run(~r/font-size="([\d.]+)"/, long, capture: :all_but_first)

      assert String.to_float(long_size) < String.to_float(short_size)
      refute short =~ "textLength"
      assert long =~ ~s(lengthAdjust="spacingAndGlyphs")
    end

    test "wraps a long caption onto more lines instead of shrinking it" do
      caption =
        "Join us Saturday at 7pm in the main hall for dinner, music and dancing - RSVP by the 10th"

      {:ok, out} = Caption.add(@svg, caption)
      lines = Regex.scan(~r/<text[^>]*>([^<]*)<\/text>/, out, capture: :all_but_first)

      assert length(lines) == 3
      assert lines |> List.flatten() |> Enum.join(" ") == caption
      refute out =~ "textLength"

      [size] = Regex.run(~r/font-size="([\d.]+)"/, out, capture: :all_but_first)
      assert String.to_float(size) >= 290 * 0.05 - 0.1
    end

    test "never uses more than three lines" do
      caption = Enum.map_join(1..20, " ", fn _ -> "word" end) <> " " <> String.duplicate("x", 60)
      {:ok, out} = Caption.add(@svg, String.slice(caption, 0, Caption.max_length()))

      assert length(Regex.scan(~r/<text /, out)) <= 3
    end

    test "names DejaVu Sans by default, then the generic family" do
      assert {:ok, out} = Caption.add(@svg, "Scan me")
      assert out =~ ~s(font-family="'DejaVu Sans', sans-serif")
    end

    test "sets the caption in the font asked for" do
      assert {:ok, out} = Caption.add(@svg, "Scan me", font: Font.get!(:pacifico))
      assert out =~ ~s(font-family="'Pacifico', cursive")
    end

    test "sizes and spaces text by the font's measurements" do
      text = String.duplicate("menu ", 6)

      size = fn font, text ->
        font_size(Caption.add(@svg, text, font: Font.get!(font), format: :png))
      end

      # Oswald is condensed: in a PNG the same text fits at a larger size...
      assert size.(:oswald, text) > size.(:sans, text)

      # ...unless it has a letter Oswald lacks, drawn in DejaVu Sans instead.
      greek = String.duplicate("μενού ", 6)
      assert size.(:oswald, greek) == size.(:sans, greek)

      # Pacifico's tall swashes get more room between lines.
      {:ok, sans} = Caption.add(@svg, @two_lines)
      {:ok, script} = Caption.add(@svg, @two_lines, font: Font.get!(:pacifico))
      assert line_gap(script) / font_size({:ok, script}) > line_gap(sans) / font_size({:ok, sans})
    end

    test "sizes SVG text for a viewer that lacks the font" do
      text = String.duplicate("menu ", 6)

      for name <- [:inter, :oswald, :pacifico] do
        {:ok, out} = Caption.add(@svg, text, font: Font.get!(name))
        assert {name, font_size({:ok, out})} == {name, font_size(Caption.add(@svg, text))}
      end
    end

    test "refuses SVG it doesn't recognise" do
      assert {:error, :unexpected_svg} = Caption.add("<svg viewBox=\"0 0 1 1\"/>", "x")
    end
  end
end
