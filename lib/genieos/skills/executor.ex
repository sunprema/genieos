defmodule Genieos.Skills.Executor do
  @moduledoc """
  Dispatches skill execution based on `execution_type`.

  Supported types:
  - `:elixir` — evaluates `execution_body` via `Code.eval_string/2` with
    the `arguments` map bound as `args`. Only runs on certified skills.
  - `:shell` — executes `execution_body` as a shell command via `System.cmd/3`.
    The arguments map is injected as environment variables.
  - `:http` — POSTs arguments as JSON to the URL in `execution_body`.

  Returns `{:ok, result}` or `{:error, reason}`.

  Execution is bounded by `skill.timeout_ms` via `Task.yield/2`.
  """

  require Logger

  @doc """
  Runs the skill and returns `{:ok, result}` or `{:error, reason}`.
  `result` is whatever the executor produces — a map for `:http`, a term
  for `:elixir`, and `{stdout, exit_code}` for `:shell`.
  """
  def run(%Genieos.Skills.Skill{} = skill, arguments) do
    timeout = skill.timeout_ms || 30_000

    task =
      Task.async(fn ->
        execute(skill.execution_type, skill.execution_body, arguments)
      end)

    case Task.yield(task, timeout) do
      {:ok, result} ->
        result

      nil ->
        Task.shutdown(task, :brutal_kill)
        Logger.warning("[Executor] skill=#{skill.id} timed out after #{timeout}ms")
        {:error, :timeout}
    end
  end

  # ── Private dispatchers ───────────────────────────────────────────────────

  defp execute(:elixir, body, arguments) do
    try do
      {result, _bindings} = Code.eval_string(body, args: arguments)
      {:ok, result}
    rescue
      e ->
        Logger.error("[Executor] elixir execution failed: #{Exception.message(e)}")
        {:error, Exception.message(e)}
    end
  end

  defp execute(:shell, body, arguments) do
    env =
      arguments
      |> Enum.map(fn {k, v} -> {to_string(k), to_string(v)} end)

    try do
      case System.cmd("sh", ["-c", body], env: env, stderr_to_stdout: true) do
        {output, 0} -> {:ok, %{output: output, exit_code: 0}}
        {output, code} -> {:error, %{output: output, exit_code: code}}
      end
    rescue
      e ->
        Logger.error("[Executor] shell execution failed: #{Exception.message(e)}")
        {:error, Exception.message(e)}
    end
  end

  defp execute(:http, url, arguments) do
    try do
      case Req.post(url, json: arguments) do
        {:ok, %Req.Response{status: status, body: body}} when status in 200..299 ->
          {:ok, body}

        {:ok, %Req.Response{status: status, body: body}} ->
          Logger.warning("[Executor] http skill returned #{status}: #{inspect(body)}")
          {:error, %{status: status, body: body}}

        {:error, reason} ->
          Logger.error("[Executor] http skill request failed: #{inspect(reason)}")
          {:error, reason}
      end
    rescue
      e ->
        Logger.error("[Executor] http execution failed: #{Exception.message(e)}")
        {:error, Exception.message(e)}
    end
  end
end
