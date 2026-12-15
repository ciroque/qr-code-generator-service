defmodule QrCodeGenSvc.Style do
  @moduledoc """
  How a code looks, checked from a request's `style` object.

  Every field is optional; the defaults draw the classic code. Any style
  other than the default needs SVG output.

  Colours must keep the code scannable: each colour of the code (`color`,
  or both of `gradient`) must be darker than `background`, with a WCAG
  contrast ratio of at least 4.5:1.

  A `logo` (see `QrCodeGenSvc.Render.Logo`) makes the code use the
  highest error correction, which holds less data.
  """

  alias QrCodeGenSvc.Color
  alias QrCodeGenSvc.Render.{Eyes, Logo, Shape}

  defstruct shape: :square,
            eyes: :square,
            color: "#000000",
            gradient: nil,
            background: "#ffffff",
            logo: nil

  @type t :: %__MODULE__{
          shape: atom(),
          eyes: atom(),
          color: Color.t(),
          gradient: [Color.t()] | nil,
          background: Color.t(),
          logo: Logo.t() | nil
        }

  @min_contrast 4.5

  @fields ~w(shape eyes color gradient background logo)

  @doc "The fields a style object may have."
  def fields, do: @fields

  @doc "Whether `style` is the classic look."
  def default?(style), do: style == %__MODULE__{}

  @doc """
  Checks a request's `style` value. Returns `{:ok, %Style{}}` (the default
  when it is missing) or `{:error, message}`.
  """
  @spec validate(term()) :: {:ok, t()} | {:error, String.t()}
  def validate(nil), do: {:ok, %__MODULE__{}}

  def validate(params) when is_map(params) do
    with :ok <- known_fields(params),
         {:ok, shape} <- choice(params, "shape", Shape.names(), :square),
         {:ok, eyes} <- choice(params, "eyes", Eyes.names(), :square),
         {:ok, color} <- color(params, "color", "#000000"),
         {:ok, gradient} <- gradient(params),
         {:ok, background} <- color(params, "background", "#ffffff"),
         :ok <- one_paint(params),
         :ok <- contrast(gradient || [color], background),
         {:ok, logo} <- logo(params) do
      {:ok,
       %__MODULE__{
         shape: shape,
         eyes: eyes,
         color: if(gradient, do: "#000000", else: color),
         gradient: gradient,
         background: background,
         logo: logo
       }}
    end
  end

  def validate(_params), do: {:error, "style must be an object"}

  defp known_fields(params) do
    case params |> Map.keys() |> Enum.reject(&(&1 in @fields)) |> Enum.sort() do
      [] -> :ok
      unknown -> {:error, "unknown style field: #{Enum.map_join(unknown, ", ", &to_string/1)}"}
    end
  end

  defp color(params, field, default) do
    case Map.get(params, field) do
      value when value in [nil, ""] -> {:ok, default}
      value -> parse_color(value, "style.#{field}")
    end
  end

  defp parse_color(value, name) do
    case Color.parse(value) do
      {:ok, color} -> {:ok, color}
      :error -> {:error, "#{name} must be a colour like #1a2b3c"}
    end
  end

  defp gradient(params) do
    case Map.get(params, "gradient") do
      nil ->
        {:ok, nil}

      [from, to] ->
        with {:ok, from} <- parse_color(from, "style.gradient"),
             {:ok, to} <- parse_color(to, "style.gradient"),
             do: {:ok, [from, to]}

      _ ->
        {:error, "style.gradient must be a list of two colours"}
    end
  end

  defp logo(params) do
    case Map.get(params, "logo") do
      value when value in [nil, ""] -> {:ok, nil}
      value -> Logo.validate(value)
    end
  end

  defp one_paint(%{"color" => color, "gradient" => gradient})
       when color not in [nil, ""] and gradient != nil,
       do: {:error, "give style.color or style.gradient, not both"}

  defp one_paint(_params), do: :ok

  defp contrast(colors, background) do
    Enum.reduce_while(colors, :ok, fn color, :ok ->
      ratio = Color.contrast(color, background)

      cond do
        Color.luminance(color) >= Color.luminance(background) ->
          {:halt, {:error, "#{color} must be darker than the background #{background}"}}

        ratio < @min_contrast ->
          {:halt,
           {:error,
            "#{color} has too little contrast with the background #{background} " <>
              "(#{Float.round(ratio, 1)}:1, needs #{@min_contrast}:1)"}}

        true ->
          {:cont, :ok}
      end
    end)
  end

  # Matches a string against the names; never String.to_atom on input.
  defp choice(params, field, names, default) do
    case Map.get(params, field) do
      value when value in [nil, ""] ->
        {:ok, default}

      value ->
        case Enum.find(names, &(Atom.to_string(&1) == value)) do
          nil -> {:error, "style.#{field} must be one of: #{Enum.join(names, ", ")}"}
          name -> {:ok, name}
        end
    end
  end
end
