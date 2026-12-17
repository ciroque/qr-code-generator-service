defmodule QrCodeGenSvc.Render.PngNativeTest do
  # Not async: microstate accounting is VM-wide.
  use ExUnit.Case, async: false

  alias QrCodeGenSvc.{Generator, Style}
  alias QrCodeGenSvc.Render.Png
  alias QrCodeGenSvc.Render.Png.Native

  test "renders on dirty CPU schedulers, not normal ones" do
    {:ok, svg} =
      Generator.generate_qr_code(String.duplicate("x", 1663), :svg,
        style: %Style{shape: :rounded}
      )

    {:ok, _} = Png.render(svg)

    :msacc.start()
    {micros, {:ok, _png}} = :timer.tc(fn -> Png.render(svg) end)
    :msacc.stop()

    dirty =
      :msacc.stats()
      |> Enum.filter(&(&1.type == :dirty_cpu_scheduler))
      |> Enum.map(& &1.counters.emulator)
      |> Enum.sum()

    # On a normal scheduler this would be close to none of it.
    assert dirty > micros * 0.5,
           "only #{div(dirty, 1000)} of #{div(micros, 1000)} ms ran on dirty CPU schedulers"
  end

  test "reports SVG it can't parse as an error" do
    {:ok, fonts} = Native.load_fonts([], "DejaVu Sans")
    assert {:error, message} = Native.render("<svg", fonts, System.tmp_dir!())
    assert is_binary(message)
  end

  test "refuses a DTD" do
    {:ok, fonts} = Native.load_fonts([], "DejaVu Sans")

    svg =
      ~s(<!DOCTYPE svg [<!ENTITY a "b">]><svg xmlns="http://www.w3.org/2000/svg" width="1" height="1"/>)

    assert {:error, _} = Native.render(svg, fonts, System.tmp_dir!())
  end

  test "reports a font file it can't load as an error" do
    assert {:error, message} = Native.load_fonts(["/nonexistent.ttf"], "DejaVu Sans")
    assert message =~ "nonexistent.ttf"
  end
end
