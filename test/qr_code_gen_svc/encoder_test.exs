defmodule QrCodeGenSvc.EncoderTest do
  use ExUnit.Case, async: true

  alias QrCodeGenSvc.{Encoder, Matrix}
  alias QrCodeGenSvc.Encoder.Builtin

  test "encodes with the builtin adapter" do
    assert Encoder.encode("hello", :quartile) ==
             Builtin.encode("hello", :quartile)

    {:ok, %Matrix{size: 21}} = Encoder.encode("hello", :quartile)
  end

  test "a higher level of error correction needs a bigger code" do
    {:ok, low} = Encoder.encode(String.duplicate("a", 40), :low)
    {:ok, high} = Encoder.encode(String.duplicate("a", 40), :high)
    assert high.size > low.size
  end

  test "reports data too long to encode as an error" do
    assert {:error, _} = Encoder.encode(String.duplicate("x", 1300), :high)
  end
end
