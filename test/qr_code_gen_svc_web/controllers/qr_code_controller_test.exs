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

    test "accepts data at the size limit", %{conn: conn} do
      data = String.duplicate("x", QrCodeGenSvc.Generator.max_bytes())

      assert %{"qr_code" => _} =
               conn |> post(~p"/api/qr-code", %{data: data}) |> json_response(200)
    end

    test "returns 413 when data is over the size limit", %{conn: conn} do
      data = String.duplicate("x", QrCodeGenSvc.Generator.max_bytes() + 1)
      assert %{"error" => _} = conn |> post(~p"/api/qr-code", %{data: data}) |> json_response(413)
    end

    test "refuses a body over the parser limit with 413", %{conn: conn} do
      body = Jason.encode!(%{data: String.duplicate("x", 20_000)})

      assert_error_sent 413, fn ->
        conn
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/qr-code", body)
      end
    end

    test "refuses multipart bodies", %{conn: conn} do
      conn =
        conn
        |> put_req_header("content-type", "multipart/form-data; boundary=b")
        |> post(
          ~p"/api/qr-code",
          "--b\r\nContent-Disposition: form-data; name=\"data\"\r\n\r\nhi\r\n--b--\r\n"
        )

      assert %{"error" => _} = json_response(conn, 400)
    end

    test "does not turn request keys into atoms", %{conn: conn} do
      key = "unseen_key_#{System.unique_integer([:positive])}"
      post(conn, ~p"/api/qr-code", %{"data" => "x", key => 1})
      assert_raise ArgumentError, fn -> String.to_existing_atom(key) end
    end
  end
end
