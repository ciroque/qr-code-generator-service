defmodule QrCodeGenSvc.ColorTest do
  use ExUnit.Case, async: true

  alias QrCodeGenSvc.Color

  test "parses #rrggbb in any case, to lower case" do
    assert {:ok, "#1a2b3c"} = Color.parse("#1A2b3C")

    for bad <- ["1a2b3c", "#1a2b3", "#1a2b3g", "#fff", "red", 5, nil],
        do: assert(:error = Color.parse(bad))
  end

  test "contrast ratios match WCAG" do
    assert Color.contrast("#000000", "#ffffff") == 21.0
    assert Color.contrast("#ffffff", "#ffffff") == 1.0
    # WCAG's own example: #767676 on white is just over 4.5:1.
    assert_in_delta Color.contrast("#767676", "#ffffff"), 4.54, 0.01
  end
end
