defmodule QrCodeGenSvc.Render.Png.Native do
  @moduledoc """
  The resvg NIFs in `native/qrcgs_png`, built by Rustler.

  Both run on dirty CPU schedulers, so a long render never holds one of
  the VM's normal schedulers. Use them through `QrCodeGenSvc.Render.Png`.
  """

  # Always optimised: a debug build of resvg is many times slower, even in tests.
  use Rustler, otp_app: :qr_code_gen_svc, crate: "qrcgs_png", mode: :release

  @doc "Loads font files into a database; `fallback` serves every generic family."
  @spec load_fonts([String.t()], String.t()) :: {:ok, reference()} | {:error, String.t()}
  def load_fonts(_files, _fallback), do: :erlang.nif_error(:nif_not_loaded)

  @doc "Rasterises `svg` at its own size, using `fonts` from `load_fonts/2`."
  @spec render(binary(), reference(), String.t()) :: {:ok, binary()} | {:error, String.t()}
  def render(_svg, _fonts, _resources_dir), do: :erlang.nif_error(:nif_not_loaded)
end
