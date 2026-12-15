defmodule QrCodeGenSvc.Font do
  @moduledoc """
  The fonts a caption can be set in. The font files are bundled in
  `priv/fonts`, with their licences, and loaded by `QrCodeGenSvc.Render.Png`.

  A PNG caption is drawn in the chosen font exactly. An SVG caption only
  names it, followed by a generic family, so a viewer without the font
  installed shows its own font of that kind instead.

  Each font also carries the measurements the caption layout needs:

    * `:em_width` - the average glyph width, as a fraction of the font
      size, with about 10% to spare so text is shrunk before it can
      overflow. Measured over mixed-case English text and digits.
    * `:line_height` - the distance between lines, as a fraction of the
      font size. Fonts with tall ascenders and descenders need more.
  """

  @enforce_keys [:name, :family, :generic, :file, :em_width, :line_height]
  defstruct @enforce_keys

  @type name :: :sans | :serif | :mono | :inter | :oswald | :pacifico

  @type t :: %__MODULE__{
          name: name(),
          family: String.t(),
          generic: String.t(),
          file: String.t(),
          em_width: float(),
          line_height: float()
        }

  # Keyword lists, made into structs by all/0: a module can't build its
  # own struct at compile time.
  @fonts [
    [
      name: :sans,
      family: "DejaVu Sans",
      generic: "sans-serif",
      file: "DejaVuSans.ttf",
      em_width: 0.6,
      line_height: 1.25
    ],
    [
      name: :serif,
      family: "DejaVu Serif",
      generic: "serif",
      file: "DejaVuSerif.ttf",
      em_width: 0.62,
      line_height: 1.25
    ],
    [
      name: :mono,
      family: "DejaVu Sans Mono",
      generic: "monospace",
      file: "DejaVuSansMono.ttf",
      em_width: 0.62,
      line_height: 1.25
    ],
    [
      name: :inter,
      family: "Inter",
      generic: "sans-serif",
      file: "Inter.ttf",
      em_width: 0.57,
      line_height: 1.25
    ],
    [
      name: :oswald,
      family: "Oswald",
      generic: "sans-serif",
      file: "Oswald.ttf",
      em_width: 0.43,
      line_height: 1.45
    ],
    [
      name: :pacifico,
      family: "Pacifico",
      generic: "cursive",
      file: "Pacifico-Regular.ttf",
      em_width: 0.53,
      line_height: 1.7
    ]
  ]

  @default :sans

  @doc "Every font, the default first."
  @spec all() :: [t()]
  def all, do: Enum.map(@fonts, &struct!(__MODULE__, &1))

  @doc "The fonts' names, in the order the API lists them."
  @spec names() :: [name()]
  def names, do: Enum.map(@fonts, &Keyword.fetch!(&1, :name))

  @doc "The font a caption gets when none is asked for."
  @spec default() :: t()
  def default, do: get!(@default)

  @doc "The font called `name`."
  @spec get!(name()) :: t()
  def get!(name),
    do: Enum.find(all(), &(&1.name == name)) || raise(ArgumentError, "no font #{inspect(name)}")

  @doc """
  Checks a font name from a request. Returns `{:ok, font}`, the default
  when there is none, or `{:error, message}`.
  """
  @spec validate(term()) :: {:ok, t()} | {:error, String.t()}
  def validate(name) when name in [nil, ""], do: {:ok, default()}

  # Never String.to_atom on input: compare against the known names.
  def validate(name) when is_binary(name) do
    case Enum.find(all(), &(Atom.to_string(&1.name) == name)) do
      nil -> {:error, "font must be one of: #{Enum.join(names(), ", ")}"}
      font -> {:ok, font}
    end
  end

  def validate(_name), do: {:error, "font must be a string"}

  @doc ~s{The SVG `font-family` value: the font, then its generic family.}
  @spec css_family(t()) :: String.t()
  def css_family(%__MODULE__{family: family, generic: generic}), do: "'#{family}', #{generic}"
end
