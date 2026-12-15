defmodule QrCodeGenSvcTest do
  use ExUnit.Case, async: true

  test "version/0 is the version in mix.exs" do
    assert QrCodeGenSvc.version() == Mix.Project.config()[:version]
  end
end
