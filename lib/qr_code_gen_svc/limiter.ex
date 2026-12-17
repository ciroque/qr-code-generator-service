defmodule QrCodeGenSvc.Limiter do
  @moduledoc """
  Runs QR code generations each in a process of its own, a few at a time,
  so that no request can take the node down with it.

    * **At most `max_concurrent` at once.** A request past that is turned
      away at once with `{:error, :busy}`, rather than queued: the client
      can retry, and the pod's memory stays bounded. The default is one per
      scheduler, since generation is CPU-bound.
    * **A heap cap.** Each generation runs with `max_heap_size`, shared
      binaries included, so one that would need more is killed alone
      (`{:error, :heap_limit}`) instead of the pod being OOM-killed.
    * **A deadline.** One still running after `timeout` ms is stopped
      (`{:error, :timeout}`).

  The limiter process only keeps count. It starts each worker and is the
  only one to monitor it, so a slot is always free again by the time the
  caller hears how its worker ended, and a caller that sends one request
  after another never finds its own last slot still taken. The work and its
  memory are the worker's; the result goes straight to the caller.

  Config, under `config :qr_code_gen_svc, QrCodeGenSvc.Limiter`, or as
  options to `start_link/1`: `:max_concurrent`, `:max_heap_mb` and
  `:timeout`. `QCGS_MAX_CONCURRENT` sets the first in a release.
  """

  use GenServer

  require Logger

  # The heaviest code (version 40, rounded or connected, with a logo, as
  # PNG) needs 32-48 MB; 64 leaves headroom.
  @defaults [max_heap_mb: 64, timeout: 10_000]

  @type error :: :busy | :heap_limit | :timeout

  def start_link(opts \\ []) do
    {name, opts} = Keyword.pop(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, opts, name: name)
  end

  @doc """
  Runs `fun` in a worker and returns what it returns, or `{:error, reason}`
  when it can't: `t:error/0`, or `{:crashed, reason}`.
  """
  @spec run((-> result), GenServer.server()) :: result | {:error, error() | {:crashed, term()}}
        when result: term()
  def run(fun, server \\ __MODULE__) when is_function(fun, 0) do
    case GenServer.call(server, {:start, fun}) do
      {:ok, worker, timeout} -> await(server, worker, timeout)
      :busy -> {:error, :busy}
    end
  end

  defp await(server, worker, timeout) do
    receive do
      {^worker, :result, result} -> result
      {^worker, :ended, :killed} -> {:error, :heap_limit}
      {^worker, :ended, reason} -> {:error, {:crashed, reason}}
    after
      timeout ->
        GenServer.call(server, {:stop, worker})

        # Whatever it sent before it was stopped.
        receive do
          {^worker, _, _} -> :ok
        after
          0 -> :ok
        end

        {:error, :timeout}
    end
  end

  @doc "How many generations are running now."
  def running(server \\ __MODULE__), do: GenServer.call(server, :running)

  @impl true
  def init(opts) do
    config =
      @defaults
      |> Keyword.put(:max_concurrent, System.schedulers_online())
      |> Keyword.merge(Application.get_env(:qr_code_gen_svc, __MODULE__, []))
      |> Keyword.merge(opts)

    {:ok,
     %{
       max: Keyword.fetch!(config, :max_concurrent),
       # max_heap_size is in words.
       heap_words:
         div(Keyword.fetch!(config, :max_heap_mb) * 1024 * 1024, :erlang.system_info(:wordsize)),
       timeout: Keyword.fetch!(config, :timeout),
       # The running workers: pid => {monitor ref, caller}.
       workers: %{}
     }}
  end

  @impl true
  def handle_call({:start, _fun}, _from, %{workers: workers, max: max} = state)
      when map_size(workers) >= max do
    {:reply, :busy, state}
  end

  def handle_call({:start, fun}, {caller, _tag}, state) do
    limiter = self()

    work = fn ->
      result = fun.()
      # Free the slot before the caller has the result.
      GenServer.call(limiter, :done)
      send(caller, {self(), :result, result})
    end

    {worker, ref} =
      :erlang.spawn_opt(work, [
        :monitor,
        max_heap_size: %{
          size: state.heap_words,
          kill: true,
          # Logged here rather than by the runtime, without the heap dump.
          error_logger: false,
          include_shared_binaries: true
        }
      ])

    workers = Map.put(state.workers, worker, {ref, caller})
    {:reply, {:ok, worker, state.timeout}, %{state | workers: workers}}
  end

  def handle_call(:done, {worker, _tag}, state) do
    {:reply, :ok, forget(state, worker)}
  end

  def handle_call({:stop, worker}, _from, state) do
    if Map.has_key?(state.workers, worker) do
      Logger.warning("a QR code generation was stopped at its deadline")
      Process.exit(worker, :kill)
    end

    {:reply, :ok, forget(state, worker)}
  end

  def handle_call(:running, _from, state), do: {:reply, map_size(state.workers), state}

  # A worker that ended without reporting :done: killed at the heap cap, or
  # crashed. Its caller hears of it only now that the slot is free.
  @impl true
  def handle_info({:DOWN, _ref, :process, worker, reason}, state) do
    case Map.fetch(state.workers, worker) do
      {:ok, {_ref, caller}} ->
        if reason == :killed,
          do: Logger.warning("a QR code generation was stopped at its heap limit")

        send(caller, {worker, :ended, reason})
        {:noreply, %{state | workers: Map.delete(state.workers, worker)}}

      :error ->
        {:noreply, state}
    end
  end

  defp forget(state, worker) do
    case Map.pop(state.workers, worker) do
      {{ref, _caller}, workers} ->
        Process.demonitor(ref, [:flush])
        %{state | workers: workers}

      {nil, _workers} ->
        state
    end
  end
end
