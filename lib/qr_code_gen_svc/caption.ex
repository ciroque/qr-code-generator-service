defmodule QrCodeGenSvc.Caption do
  @moduledoc """
  Adds a text caption under an SVG QR code, wrapped onto up to three
  lines when it is long.

  The QR code's own SVG is kept as it is and nested in an outer SVG that is
  taller by a caption band, so the caption never covers the code or its
  quiet zone. The text is drawn by whatever renders the SVG, in the
  chosen `QrCodeGenSvc.Font` if it has it, so it stays sharp at any size.
  """

  alias QrCodeGenSvc.Font

  @max_length 100

  # Font sizes, as fractions of the code's width: the largest a caption
  # gets, and the smallest it is allowed to shrink to before it wraps.
  @largest 0.08
  @readable 0.05
  @max_lines 3

  def max_length, do: @max_length

  @doc """
  Checks a caption from a request. Returns `{:ok, nil}` when there is
  none, `{:ok, text}` with surrounding whitespace trimmed, or
  `{:error, message}`.
  """
  @spec validate(term()) :: {:ok, String.t() | nil} | {:error, String.t()}
  def validate(nil), do: {:ok, nil}

  def validate(caption) when is_binary(caption) do
    text = String.trim(caption)

    cond do
      text == "" ->
        {:ok, nil}

      not String.valid?(text) ->
        {:error, "caption must be valid UTF-8"}

      String.length(text) > @max_length ->
        {:error, "caption is longer than #{@max_length} characters"}

      Regex.match?(~r/[\x00-\x1F\x7F]/u, text) ->
        {:error, "caption must be a single line of text"}

      true ->
        {:ok, text}
    end
  end

  def validate(_caption), do: {:error, "caption must be a string"}

  @doc """
  Wraps `svg` in a taller SVG with `text` centred underneath it.

  Options: `:color` for the text and `:background` for the band behind
  it, both `#rrggbb`, black on white by default; `:font`, a
  `QrCodeGenSvc.Font`, `Font.default/0` by default; `:format`, `:svg`
  (the default) or `:png`, the output the SVG becomes, since an SVG
  viewer may not have the font (see `Font.layout_width/3`).
  """
  @spec add(binary(), String.t(), keyword()) :: {:ok, binary()} | {:error, :unexpected_svg}
  def add(svg, text, opts \\ []) do
    case Regex.run(~r/\A<svg width="(\d+)" height="(\d+)"/, svg, capture: :all_but_first) do
      [w, h] -> {:ok, wrap(svg, String.to_integer(w), String.to_integer(h), text, opts)}
      nil -> {:error, :unexpected_svg}
    end
  end

  defp wrap(svg, width, height, text, opts) do
    color = Keyword.get(opts, :color, "#000000")
    background = Keyword.get(opts, :background, "#ffffff")
    font = Keyword.get(opts, :font) || Font.default()
    em_width = Font.layout_width(font, text, Keyword.get(opts, :format, :svg))
    available = width * 0.9
    lines = layout(text, available, width * @readable, em_width)
    longest = lines |> Enum.map(&String.length/1) |> Enum.max()

    # As large as reads well, smaller when the longest line needs it, never
    # under 8px.
    font_size =
      (available / (em_width * longest))
      |> min(width * @largest)
      |> max(8.0)
      |> Float.round(1)

    line_height = font_size * font.line_height
    # Half a line of space above and below the text.
    band = Float.round(font_size + line_height * length(lines), 1)
    total = height + band

    texts =
      lines
      |> Enum.with_index()
      |> Enum.map(fn {line, i} ->
        y = Float.round(height + font_size / 2 + line_height * (i + 0.5), 1)
        text_element(line, {width / 2, y}, font_size, {available, em_width}, color, font)
      end)

    ~s(<svg xmlns="http://www.w3.org/2000/svg" width="#{width}" height="#{total}" viewBox="0 0 #{width} #{total}">) <>
      ~s(<rect width="100%" height="100%" fill="#{background}"/>) <>
      svg <> Enum.join(texts) <> "</svg>"
  end

  defp text_element(line, {x, y}, font_size, {available, em_width}, color, font) do
    # At the 8px floor a long line could still be too wide: make the
    # renderer squeeze it into the available width instead of clipping it.
    fit =
      if em_width * String.length(line) * font_size > available,
        do: ~s( textLength="#{Float.round(available, 1)}" lengthAdjust="spacingAndGlyphs"),
        else: ""

    ~s(<text x="#{x}" y="#{y}" font-family="#{Font.css_family(font)}" font-size="#{font_size}") <>
      ~s( fill="#{color}" text-anchor="middle" dominant-baseline="central"#{fit}>) <>
      escape(line) <> "</text>"
  end

  # Breaks the caption at spaces into as few lines as fit at a readable
  # size, at most @max_lines. Past that, the lines get longer and the text
  # smaller.
  defp layout(text, available, readable_size, em_width) do
    words = String.split(text)
    per_line = trunc(available / (em_width * readable_size))
    lines = fill(words, per_line)

    if length(lines) <= @max_lines,
      do: lines,
      else: fit_lines(words, div(String.length(text) + @max_lines - 1, @max_lines))
  end

  defp fit_lines(words, per_line) do
    lines = fill(words, per_line)
    if length(lines) <= @max_lines, do: lines, else: fit_lines(words, per_line + 1)
  end

  # Greedy line filling; a word longer than the limit gets a line to itself.
  defp fill(words, limit) do
    {lines, current} =
      Enum.reduce(words, {[], ""}, fn word, {lines, current} ->
        cond do
          current == "" ->
            {lines, word}

          String.length(current) + 1 + String.length(word) <= limit ->
            {lines, current <> " " <> word}

          true ->
            {[current | lines], word}
        end
      end)

    Enum.reverse([current | lines])
  end

  defp escape(text) do
    text
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
    |> String.replace("\"", "&quot;")
    |> String.replace("'", "&apos;")
  end
end
