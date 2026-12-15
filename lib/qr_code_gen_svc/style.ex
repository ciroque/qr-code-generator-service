defmodule QrCodeGenSvc.Style do
  @moduledoc """
  How a code looks, checked from a request's `style` object.

  Every field is optional; the defaults draw the classic code. Any style
  other than the default needs SVG output.
  """

  alias QrCodeGenSvc.Render.{Eyes, Shape}

  defstruct shape: :square, eyes: :square

  @type t :: %__MODULE__{shape: atom(), eyes: atom()}

  @fields ~w(shape eyes)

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
         {:ok, eyes} <- choice(params, "eyes", Eyes.names(), :square) do
      {:ok, %__MODULE__{shape: shape, eyes: eyes}}
    end
  end

  def validate(_params), do: {:error, "style must be an object"}

  defp known_fields(params) do
    case params |> Map.keys() |> Enum.reject(&(&1 in @fields)) |> Enum.sort() do
      [] -> :ok
      unknown -> {:error, "unknown style field: #{Enum.map_join(unknown, ", ", &to_string/1)}"}
    end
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
