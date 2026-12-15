defmodule QrCodeGenSvcWeb.QrCodeControllerTest do
  use QrCodeGenSvcWeb.ConnCase, async: true

  describe "GET /api/qr-code" do
    test "reports ok", %{conn: conn} do
      assert %{"status" => "ok"} = conn |> get(~p"/api/qr-code") |> json_response(200)
    end
  end

  describe "POST /api/qr-code" do
    test "returns an SVG for string data", %{conn: conn} do
      body = conn |> post(~p"/api/qr-code", %{data: "hello"}) |> json_response(200)

      assert %{"format" => "svg", "qr_code" => svg} = body
      assert svg =~ "<svg"
    end

    test "encodes JSON object data instead of crashing", %{conn: conn} do
      body = conn |> post(~p"/api/qr-code", %{data: %{a: 1}}) |> json_response(200)
      assert body["qr_code"] =~ "<svg"
    end

    test "rejects a request without data", %{conn: conn} do
      assert %{"error" => _} = conn |> post(~p"/api/qr-code", %{}) |> json_response(400)
    end

    test "rejects empty data", %{conn: conn} do
      assert %{"error" => _} = conn |> post(~p"/api/qr-code", %{data: ""}) |> json_response(400)
    end

    test "returns 422 when data is too long to encode", %{conn: conn} do
      conn = post(conn, ~p"/api/qr-code", %{data: String.duplicate("x", 5000)})
      assert %{"error" => _} = json_response(conn, 422)
    end

    test "does not turn request keys into atoms", %{conn: conn} do
      key = "unseen_key_#{System.unique_integer([:positive])}"
      post(conn, ~p"/api/qr-code", %{"data" => "x", key => 1})
      assert_raise ArgumentError, fn -> String.to_existing_atom(key) end
    end
  end
end
