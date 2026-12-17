defmodule QrCodeGenSvc.LimiterTest do
  use ExUnit.Case, async: true

  alias QrCodeGenSvc.Limiter

  defp start(opts) do
    name = :"limiter_#{System.unique_integer([:positive])}"
    start_supervised!({Limiter, Keyword.put(opts, :name, name)})
    name
  end

  test "returns what the function returns, run in another process" do
    limiter = start(max_concurrent: 1)
    me = self()

    assert {:ok, pid} = Limiter.run(fn -> {:ok, self()} end, limiter)
    assert pid != me
    assert Limiter.running(limiter) == 0
  end

  test "a client sending one request after another never finds its slot taken" do
    limiter = start(max_concurrent: 1)

    for i <- 1..200 do
      assert Limiter.run(fn -> i end, limiter) == i
    end
  end

  test "turns a request away when every slot is taken, and frees the slot after" do
    limiter = start(max_concurrent: 1)
    test = self()

    blocker =
      Task.async(fn ->
        Limiter.run(
          fn ->
            send(test, :started)

            receive do
              :go -> :first
            end
          end,
          limiter
        )
      end)

    assert_receive :started
    assert Limiter.run(fn -> :second end, limiter) == {:error, :busy}

    # The worker, not the task, is waiting for :go.
    [{worker, _}] = worker_of(limiter)
    send(worker, :go)
    assert Task.await(blocker) == :first
    assert Limiter.run(fn -> :third end, limiter) == :third
  end

  test "kills a function that outgrows the heap cap, and only it" do
    limiter = start(max_concurrent: 1, max_heap_mb: 8)

    assert Limiter.run(fn -> Enum.to_list(1..5_000_000) end, limiter) == {:error, :heap_limit}
    assert Limiter.run(fn -> :fine end, limiter) == :fine
    assert Limiter.running(limiter) == 0
  end

  test "counts large binaries against the cap too" do
    limiter = start(max_concurrent: 1, max_heap_mb: 8)

    assert Limiter.run(fn -> byte_size(:binary.copy("x", 32 * 1024 * 1024)) end, limiter) ==
             {:error, :heap_limit}
  end

  test "stops a function that runs past the deadline" do
    limiter = start(max_concurrent: 1, timeout: 50)

    assert Limiter.run(fn -> Process.sleep(:infinity) end, limiter) == {:error, :timeout}
    assert Limiter.run(fn -> :fine end, limiter) == :fine
  end

  test "reports a crash without crashing the caller" do
    limiter = start(max_concurrent: 1)

    ExUnit.CaptureLog.capture_log(fn ->
      assert {:error, {:crashed, _}} = Limiter.run(fn -> raise "boom" end, limiter)
    end)

    assert Limiter.run(fn -> :fine end, limiter) == :fine
  end

  defp worker_of(limiter), do: Map.to_list(:sys.get_state(limiter).workers)
end
