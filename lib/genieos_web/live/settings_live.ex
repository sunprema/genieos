defmodule GenieosWeb.SettingsLive do
  use GenieosWeb, :live_view

  @impl true
  def mount(_params, _session, socket) do
    mcp_url = Application.get_env(:genieos, :mcp_url, "http://localhost:4000/mcp")

    socket =
      socket
      |> assign(:current_scope, %{page: :settings})
      |> assign(:active_section, "mcp")
      |> assign(:mcp_url, mcp_url)
      |> assign(:embedding_provider, Application.get_env(:genieos, :embedding_provider, :openai))
      |> assign(:copy_feedback, %{cursor: nil, claude: nil})

    {:ok, socket}
  end

  @impl true
  def handle_params(%{"section" => section}, _uri, socket) do
    {:noreply, assign(socket, :active_section, section)}
  end

  def handle_params(_params, _uri, socket), do: {:noreply, socket}

  @impl true
  def handle_event("set_section", %{"section" => section}, socket) do
    {:noreply, push_patch(socket, to: ~p"/settings?section=#{section}")}
  end

  def handle_event("copy_mcp_config", _params, socket) do
    {:noreply, assign(socket, :copy_feedback, %{cursor: "Copied!", claude: nil})}
  end

  def handle_event("copy_claude_config", _params, socket) do
    {:noreply, assign(socket, :copy_feedback, %{cursor: nil, claude: "Copied!"})}
  end

  def handle_event("clear_copy_feedback", _params, socket) do
    {:noreply, assign(socket, :copy_feedback, nil)}
  end

  defp mcp_config_json(mcp_url) do
    Jason.encode!(
      %{
        "mcpServers" => %{
          "genieos" => %{
            "url" => mcp_url,
            "headers" => %{
              "Authorization" => "Bearer <YOUR_API_KEY>"
            }
          }
        }
      },
      pretty: true
    )
  end

  defp claude_mcp_config_json(mcp_url) do
    Jason.encode!(
      %{
        "genieos" => %{
          "type" => "http",
          "url" => mcp_url,
          "headers" => %{
            "Authorization" => "Bearer <YOUR_API_KEY>"
          }
        }
      },
      pretty: true
    )
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="g-topbar">
      <span class="g-topbar-title">Settings</span>
    </div>
    <div class="g-body">
      <div class="g-page-header">
        <div>
          <div class="g-page-sub">Configure agents, policies, and integrations</div>
        </div>
      </div>

      <div class="g-settings-layout">
        <nav class="g-settings-nav">
          <button
            :for={
              {key, label} <- [
                {"mcp", "MCP server"},
                {"embedding", "Embedding model"},
                {"roles", "Agent roles"},
                {"policies", "Policy rules"}
              ]
            }
            type="button"
            class={["g-settings-nav-item", if(@active_section == key, do: "active")]}
            phx-click="set_section"
            phx-value-section={key}
          >
            {label}
          </button>
        </nav>

        <div class="g-settings-body">
          <%!-- MCP Server --%>
          <div :if={@active_section == "mcp"}>
            <div class="g-settings-section-title">MCP server</div>
            <div class="g-settings-section-sub">
              Configure your AI tools to connect to the genieos MCP endpoint.
            </div>

            <div class="g-detail-section" style="margin-top:16px">
              <div class="g-detail-section-label">MCP endpoint URL</div>
              <div class="g-code-block" style="margin-top:6px;user-select:all">{@mcp_url}</div>
            </div>

            <div class="g-detail-section">
              <div
                class="g-detail-section-label"
                style="display:flex;align-items:center;justify-content:space-between"
              >
                <span>Cursor / VS Code — <code>.cursor/mcp.json</code></span>
                <button
                  type="button"
                  class="g-btn g-btn-secondary"
                  style="font-size:11px;padding:3px 10px"
                  phx-click="copy_mcp_config"
                  id="copy-mcp-btn"
                  phx-hook="CopyToClipboard"
                  data-copy-target="mcp-config-block"
                >
                  {if @copy_feedback[:cursor], do: @copy_feedback[:cursor], else: "Copy"}
                </button>
              </div>
              <pre
                class="g-code-block"
                id="mcp-config-block"
                style="margin-top:8px;white-space:pre"
              >{mcp_config_json(@mcp_url)}</pre>
              <div style="font-size:11px;color:var(--g-text-tertiary);margin-top:8px">
                Replace <code>&lt;YOUR_API_KEY&gt;</code>
                with the <strong>External ID</strong>
                of an agent from the <.link
                  navigate={~p"/agents"}
                  style="color:var(--g-accent);text-decoration:underline"
                >
                Agents page
              </.link>.
              </div>
            </div>

            <div class="g-detail-section">
              <div
                class="g-detail-section-label"
                style="display:flex;align-items:center;justify-content:space-between"
              >
                <span>Claude Code — <code>.mcp.json</code></span>
                <button
                  type="button"
                  class="g-btn g-btn-secondary"
                  style="font-size:11px;padding:3px 10px"
                  phx-click="copy_claude_config"
                  id="copy-claude-btn"
                  phx-hook="CopyToClipboard"
                  data-copy-target="claude-config-block"
                >
                  {if @copy_feedback[:claude], do: @copy_feedback[:claude], else: "Copy"}
                </button>
              </div>
              <pre
                class="g-code-block"
                id="claude-config-block"
                style="margin-top:8px;white-space:pre"
              >{claude_mcp_config_json(@mcp_url)}</pre>
              <div style="font-size:11px;color:var(--g-text-tertiary);margin-top:8px">
                Add this to your project's <code>.mcp.json</code>
                file.
                Replace <code>&lt;YOUR_API_KEY&gt;</code>
                with the <strong>External ID</strong>
                of an agent from the <.link
                  navigate={~p"/agents"}
                  style="color:var(--g-accent);text-decoration:underline"
                >
                Agents page
              </.link>. Use <code>type: "http"</code>
                for Claude Code's HTTP transport.
              </div>
            </div>
          </div>

          <%!-- Embedding model --%>
          <div :if={@active_section == "embedding"}>
            <div class="g-settings-section-title">Embedding model</div>
            <div class="g-settings-section-sub">
              Choose how genieos generates embeddings for semantic conflict detection.
            </div>

            <div class="g-detail-section" style="margin-top:16px">
              <div class="g-detail-section-label">Active provider</div>
              <div style="display:flex;flex-direction:column;gap:8px;margin-top:8px">
                <label class="g-checkbox-item">
                  <input
                    type="radio"
                    name="provider"
                    value="openai"
                    checked={@embedding_provider == :openai}
                    disabled
                  />
                  <span>OpenAI — <code>text-embedding-3-small</code></span>
                </label>
                <label class="g-checkbox-item">
                  <input
                    type="radio"
                    name="provider"
                    value="ollama"
                    checked={@embedding_provider == :ollama}
                    disabled
                  />
                  <span>Ollama — <code>nomic-embed-text</code></span>
                </label>
              </div>
              <div class="g-info-box" style="margin-top:12px">
                <div class="g-info-box-title">Configuration via environment</div>
                <div class="g-info-box-body">
                  Set <code>EMBEDDING_PROVIDER=openai</code>
                  or <code>EMBEDDING_PROVIDER=ollama</code>
                  and restart the server to change providers. Use <code>OPENAI_API_KEY</code>
                  for OpenAI or <code>OLLAMA_BASE_URL</code>
                  for Ollama.
                </div>
              </div>
            </div>
          </div>

          <%!-- Agent roles --%>
          <div :if={@active_section == "roles"}>
            <div class="g-settings-section-title">Agent roles</div>
            <div class="g-settings-section-sub">
              Roles determine what actions an agent can perform and what risk levels it can execute.
            </div>

            <div class="g-detail-section" style="margin-top:16px">
              <div class="g-settings-role-table">
                <div class="g-settings-role-head">
                  <div>Role</div>
                  <div>Can execute</div>
                  <div>Can certify ADRs</div>
                  <div>Can manage agents</div>
                </div>
                <div
                  :for={
                    {role, exec, certify, manage} <- [
                      {"junior_patcher", "Safe skills only", "No", "No"},
                      {"code_reviewer", "Safe skills only", "No", "No"},
                      {"senior_architect", "All skills", "Yes", "No"},
                      {"devops", "All skills", "Yes", "Yes"}
                    ]
                  }
                  class="g-settings-role-row"
                >
                  <div class="g-mono">{role}</div>
                  <div style="font-size:12px">{exec}</div>
                  <div style="font-size:12px">{certify}</div>
                  <div style="font-size:12px">{manage}</div>
                </div>
              </div>
              <div class="g-info-box" style="margin-top:12px">
                <div class="g-info-box-title">Roles are defined in code</div>
                <div class="g-info-box-body">
                  Agent roles are enforced by Ash policies in the resource layer.
                  Edit <code>Genieos.Agents.Agent</code>
                  and <code>Genieos.Decisions.ADR</code>
                  policies to change role permissions.
                </div>
              </div>
            </div>
          </div>

          <%!-- Policy rules --%>
          <div :if={@active_section == "policies"}>
            <div class="g-settings-section-title">Policy rules</div>
            <div class="g-settings-section-sub">
              Global constraints applied to all skill executions via governance edges.
            </div>

            <div class="g-detail-section" style="margin-top:16px">
              <div class="g-info-box">
                <div class="g-info-box-title">Governed by the graph engine</div>
                <div class="g-info-box-body">
                  Policy enforcement happens through governance edges (ADR → Skill connections).
                  To add a policy, go to a Skill's detail page and click "Add rule".
                  Global policies that apply across all skills can be configured as governance
                  edges on multiple skills using accepted ADRs as the source.
                </div>
              </div>

              <div style="margin-top:16px">
                <.link navigate={~p"/skills"} class="g-btn g-btn-secondary">
                  View Skill Library →
                </.link>
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
    """
  end
end
