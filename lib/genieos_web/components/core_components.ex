defmodule GenieosWeb.CoreComponents do
  @moduledoc """
  Provides core UI components.

  At first glance, this module may seem daunting, but its goal is to provide
  core building blocks for your application, such as tables, forms, and
  inputs. The components consist mostly of markup and are well-documented
  with doc strings and declarative assigns. You may customize and style
  them in any way you want, based on your application growth and needs.

  The foundation for styling is Tailwind CSS, a utility-first CSS framework,
  augmented with daisyUI, a Tailwind CSS plugin that provides UI components
  and themes. Here are useful references:

    * [daisyUI](https://daisyui.com/docs/intro/) - a good place to get
      started and see the available components.

    * [Tailwind CSS](https://tailwindcss.com) - the foundational framework
      we build on. You will use it for layout, sizing, flexbox, grid, and
      spacing.

    * [Heroicons](https://heroicons.com) - see `icon/1` for usage.

    * [Phoenix.Component](https://hexdocs.pm/phoenix_live_view/Phoenix.Component.html) -
      the component system used by Phoenix. Some components, such as `<.link>`
      and `<.form>`, are defined there.

  """
  use Phoenix.Component
  use Gettext, backend: GenieosWeb.Gettext

  alias Phoenix.LiveView.JS

  @doc """
  Renders flash notices.

  ## Examples

      <.flash kind={:info} flash={@flash} />
      <.flash kind={:info} phx-mounted={show("#flash")}>Welcome Back!</.flash>
  """
  attr :id, :string, doc: "the optional id of flash container"
  attr :flash, :map, default: %{}, doc: "the map of flash messages to display"
  attr :title, :string, default: nil
  attr :kind, :atom, values: [:info, :error], doc: "used for styling and flash lookup"
  attr :rest, :global, doc: "the arbitrary HTML attributes to add to the flash container"

  slot :inner_block, doc: "the optional inner block that renders the flash message"

  def flash(assigns) do
    assigns = assign_new(assigns, :id, fn -> "flash-#{assigns.kind}" end)

    ~H"""
    <div
      :if={msg = render_slot(@inner_block) || Phoenix.Flash.get(@flash, @kind)}
      id={@id}
      phx-click={JS.push("lv:clear-flash", value: %{key: @kind}) |> hide("##{@id}")}
      role="alert"
      class="toast toast-top toast-end z-50"
      {@rest}
    >
      <div class={[
        "alert w-80 sm:w-96 max-w-80 sm:max-w-96 text-wrap",
        @kind == :info && "alert-info",
        @kind == :error && "alert-error"
      ]}>
        <.icon :if={@kind == :info} name="hero-information-circle" class="size-5 shrink-0" />
        <.icon :if={@kind == :error} name="hero-exclamation-circle" class="size-5 shrink-0" />
        <div>
          <p :if={@title} class="font-semibold">{@title}</p>
          <p>{msg}</p>
        </div>
        <div class="flex-1" />
        <button type="button" class="group self-start cursor-pointer" aria-label={gettext("close")}>
          <.icon name="hero-x-mark" class="size-5 opacity-40 group-hover:opacity-70" />
        </button>
      </div>
    </div>
    """
  end

  @doc """
  Renders a button with navigation support.

  ## Examples

      <.button>Send!</.button>
      <.button phx-click="go" variant="primary">Send!</.button>
      <.button navigate={~p"/"}>Home</.button>
  """
  attr :rest, :global, include: ~w(href navigate patch method download name value disabled)
  attr :class, :any
  attr :variant, :string, values: ~w(primary)
  slot :inner_block, required: true

  def button(%{rest: rest} = assigns) do
    variants = %{"primary" => "btn-primary", nil => "btn-primary btn-soft"}

    assigns =
      assign_new(assigns, :class, fn ->
        ["btn", Map.fetch!(variants, assigns[:variant])]
      end)

    if rest[:href] || rest[:navigate] || rest[:patch] do
      ~H"""
      <.link class={@class} {@rest}>
        {render_slot(@inner_block)}
      </.link>
      """
    else
      ~H"""
      <button class={@class} {@rest}>
        {render_slot(@inner_block)}
      </button>
      """
    end
  end

  @doc """
  Renders an input with label and error messages.

  A `Phoenix.HTML.FormField` may be passed as argument,
  which is used to retrieve the input name, id, and values.
  Otherwise all attributes may be passed explicitly.

  ## Types

  This function accepts all HTML input types, considering that:

    * You may also set `type="select"` to render a `<select>` tag

    * `type="checkbox"` is used exclusively to render boolean values

    * For live file uploads, see `Phoenix.Component.live_file_input/1`

  See https://developer.mozilla.org/en-US/docs/Web/HTML/Element/input
  for more information. Unsupported types, such as radio, are best
  written directly in your templates.

  ## Examples

  ```heex
  <.input field={@form[:email]} type="email" />
  <.input name="my-input" errors={["oh no!"]} />
  ```

  ## Select type

  When using `type="select"`, you must pass the `options` and optionally
  a `value` to mark which option should be preselected.

  ```heex
  <.input field={@form[:user_type]} type="select" options={["Admin": "admin", "User": "user"]} />
  ```

  For more information on what kind of data can be passed to `options` see
  [`options_for_select`](https://hexdocs.pm/phoenix_html/Phoenix.HTML.Form.html#options_for_select/2).
  """
  attr :id, :any, default: nil
  attr :name, :any
  attr :label, :string, default: nil
  attr :value, :any

  attr :type, :string,
    default: "text",
    values: ~w(checkbox color date datetime-local email file month number password
               search select tel text textarea time url week hidden)

  attr :field, Phoenix.HTML.FormField,
    doc: "a form field struct retrieved from the form, for example: @form[:email]"

  attr :errors, :list, default: []
  attr :checked, :boolean, doc: "the checked flag for checkbox inputs"
  attr :prompt, :string, default: nil, doc: "the prompt for select inputs"
  attr :options, :list, doc: "the options to pass to Phoenix.HTML.Form.options_for_select/2"
  attr :multiple, :boolean, default: false, doc: "the multiple flag for select inputs"
  attr :class, :any, default: nil, doc: "the input class to use over defaults"
  attr :error_class, :any, default: nil, doc: "the input error class to use over defaults"

  attr :rest, :global,
    include: ~w(accept autocomplete capture cols disabled form list max maxlength min minlength
                multiple pattern placeholder readonly required rows size step)

  def input(%{field: %Phoenix.HTML.FormField{} = field} = assigns) do
    errors = if Phoenix.Component.used_input?(field), do: field.errors, else: []

    assigns
    |> assign(field: nil, id: assigns.id || field.id)
    |> assign(:errors, Enum.map(errors, &translate_error(&1)))
    |> assign_new(:name, fn -> if assigns.multiple, do: field.name <> "[]", else: field.name end)
    |> assign_new(:value, fn -> field.value end)
    |> input()
  end

  def input(%{type: "hidden"} = assigns) do
    ~H"""
    <input type="hidden" id={@id} name={@name} value={@value} {@rest} />
    """
  end

  def input(%{type: "checkbox"} = assigns) do
    assigns =
      assign_new(assigns, :checked, fn ->
        Phoenix.HTML.Form.normalize_value("checkbox", assigns[:value])
      end)

    ~H"""
    <div class="fieldset mb-2">
      <label for={@id}>
        <input
          type="hidden"
          name={@name}
          value="false"
          disabled={@rest[:disabled]}
          form={@rest[:form]}
        />
        <span class="label">
          <input
            type="checkbox"
            id={@id}
            name={@name}
            value="true"
            checked={@checked}
            class={@class || "checkbox checkbox-sm"}
            {@rest}
          />{@label}
        </span>
      </label>
      <.error :for={msg <- @errors}>{msg}</.error>
    </div>
    """
  end

  def input(%{type: "select"} = assigns) do
    ~H"""
    <div class="fieldset mb-2">
      <label for={@id}>
        <span :if={@label} class="label mb-1">{@label}</span>
        <select
          id={@id}
          name={@name}
          class={[@class || "w-full select", @errors != [] && (@error_class || "select-error")]}
          multiple={@multiple}
          {@rest}
        >
          <option :if={@prompt} value="">{@prompt}</option>
          {Phoenix.HTML.Form.options_for_select(@options, @value)}
        </select>
      </label>
      <.error :for={msg <- @errors}>{msg}</.error>
    </div>
    """
  end

  def input(%{type: "textarea"} = assigns) do
    ~H"""
    <div class="fieldset mb-2">
      <label for={@id}>
        <span :if={@label} class="label mb-1">{@label}</span>
        <textarea
          id={@id}
          name={@name}
          class={[
            @class || "w-full textarea",
            @errors != [] && (@error_class || "textarea-error")
          ]}
          {@rest}
        >{Phoenix.HTML.Form.normalize_value("textarea", @value)}</textarea>
      </label>
      <.error :for={msg <- @errors}>{msg}</.error>
    </div>
    """
  end

  # All other inputs text, datetime-local, url, password, etc. are handled here...
  def input(assigns) do
    ~H"""
    <div class="fieldset mb-2">
      <label for={@id}>
        <span :if={@label} class="label mb-1">{@label}</span>
        <input
          type={@type}
          name={@name}
          id={@id}
          value={Phoenix.HTML.Form.normalize_value(@type, @value)}
          class={[
            @class || "w-full input",
            @errors != [] && (@error_class || "input-error")
          ]}
          {@rest}
        />
      </label>
      <.error :for={msg <- @errors}>{msg}</.error>
    </div>
    """
  end

  # Helper used by inputs to generate form errors
  defp error(assigns) do
    ~H"""
    <p class="mt-1.5 flex gap-2 items-center text-sm text-error">
      <.icon name="hero-exclamation-circle" class="size-5" />
      {render_slot(@inner_block)}
    </p>
    """
  end

  @doc """
  Renders a header with title.
  """
  slot :inner_block, required: true
  slot :subtitle
  slot :actions

  def header(assigns) do
    ~H"""
    <header class={[@actions != [] && "flex items-center justify-between gap-6", "pb-4"]}>
      <div>
        <h1 class="text-lg font-semibold leading-8">
          {render_slot(@inner_block)}
        </h1>
        <p :if={@subtitle != []} class="text-sm text-base-content/70">
          {render_slot(@subtitle)}
        </p>
      </div>
      <div class="flex-none">{render_slot(@actions)}</div>
    </header>
    """
  end

  @doc """
  Renders a table with generic styling.

  ## Examples

      <.table id="users" rows={@users}>
        <:col :let={user} label="id">{user.id}</:col>
        <:col :let={user} label="username">{user.username}</:col>
      </.table>
  """
  attr :id, :string, required: true
  attr :rows, :list, required: true
  attr :row_id, :any, default: nil, doc: "the function for generating the row id"
  attr :row_click, :any, default: nil, doc: "the function for handling phx-click on each row"

  attr :row_item, :any,
    default: &Function.identity/1,
    doc: "the function for mapping each row before calling the :col and :action slots"

  slot :col, required: true do
    attr :label, :string
  end

  slot :action, doc: "the slot for showing user actions in the last table column"

  def table(assigns) do
    assigns =
      with %{rows: %Phoenix.LiveView.LiveStream{}} <- assigns do
        assign(assigns, row_id: assigns.row_id || fn {id, _item} -> id end)
      end

    ~H"""
    <table class="table table-zebra">
      <thead>
        <tr>
          <th :for={col <- @col}>{col[:label]}</th>
          <th :if={@action != []}>
            <span class="sr-only">{gettext("Actions")}</span>
          </th>
        </tr>
      </thead>
      <tbody id={@id} phx-update={is_struct(@rows, Phoenix.LiveView.LiveStream) && "stream"}>
        <tr :for={row <- @rows} id={@row_id && @row_id.(row)}>
          <td
            :for={col <- @col}
            phx-click={@row_click && @row_click.(row)}
            class={@row_click && "hover:cursor-pointer"}
          >
            {render_slot(col, @row_item.(row))}
          </td>
          <td :if={@action != []} class="w-0 font-semibold">
            <div class="flex gap-4">
              <%= for action <- @action do %>
                {render_slot(action, @row_item.(row))}
              <% end %>
            </div>
          </td>
        </tr>
      </tbody>
    </table>
    """
  end

  @doc """
  Renders a data list.

  ## Examples

      <.list>
        <:item title="Title">{@post.title}</:item>
        <:item title="Views">{@post.views}</:item>
      </.list>
  """
  slot :item, required: true do
    attr :title, :string, required: true
  end

  def list(assigns) do
    ~H"""
    <ul class="list">
      <li :for={item <- @item} class="list-row">
        <div class="list-col-grow">
          <div class="font-bold">{item.title}</div>
          <div>{render_slot(item)}</div>
        </div>
      </li>
    </ul>
    """
  end

  @doc """
  Renders a [Heroicon](https://heroicons.com).

  Heroicons come in three styles – outline, solid, and mini.
  By default, the outline style is used, but solid and mini may
  be applied by using the `-solid` and `-mini` suffix.

  You can customize the size and colors of the icons by setting
  width, height, and background color classes.

  Icons are extracted from the `deps/heroicons` directory and bundled within
  your compiled app.css by the plugin in `assets/vendor/heroicons.js`.

  ## Examples

      <.icon name="hero-x-mark" />
      <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
  """
  attr :name, :string, required: true
  attr :class, :any, default: "size-4"

  def icon(%{name: "hero-" <> _} = assigns) do
    ~H"""
    <span class={[@name, @class]} />
    """
  end

  ## JS Commands

  def show(js \\ %JS{}, selector) do
    JS.show(js,
      to: selector,
      time: 300,
      transition:
        {"transition-all ease-out duration-300",
         "opacity-0 translate-y-4 sm:translate-y-0 sm:scale-95",
         "opacity-100 translate-y-0 sm:scale-100"}
    )
  end

  def hide(js \\ %JS{}, selector) do
    JS.hide(js,
      to: selector,
      time: 200,
      transition:
        {"transition-all ease-in duration-200", "opacity-100 translate-y-0 sm:scale-100",
         "opacity-0 translate-y-4 sm:translate-y-0 sm:scale-95"}
    )
  end

  @doc """
  Translates an error message using gettext.
  """
  def translate_error({msg, opts}) do
    # When using gettext, we typically pass the strings we want
    # to translate as a static argument:
    #
    #     # Translate the number of files with plural rules
    #     dngettext("errors", "1 file", "%{count} files", count)
    #
    # However the error messages in our forms and APIs are generated
    # dynamically, so we need to translate them by calling Gettext
    # with our gettext backend as first argument. Translations are
    # available in the errors.po file (as we use the "errors" domain).
    if count = opts[:count] do
      Gettext.dngettext(GenieosWeb.Gettext, "errors", msg, msg, count, opts)
    else
      Gettext.dgettext(GenieosWeb.Gettext, "errors", msg, opts)
    end
  end

  @doc """
  Translates the errors for a field from a keyword list of errors.
  """
  def translate_errors(errors, field) when is_list(errors) do
    for {^field, {msg, opts}} <- errors, do: translate_error({msg, opts})
  end

  # ── Genieos custom components ───────────────────────────────────────────

  @doc """
  Renders a status/risk/certification badge.

  ## Examples

      <.g_badge status={:accepted} />
      <.g_badge status={:destructive} />
  """
  attr :status, :atom, required: true

  def g_badge(assigns) do
    ~H"""
    <span class={["g-badge", badge_class(@status)]}>{humanize_status(@status)}</span>
    """
  end

  defp badge_class(:accepted), do: "g-badge-accepted"
  defp badge_class(:proposed), do: "g-badge-proposed"
  defp badge_class(:deprecated), do: "g-badge-deprecated"
  defp badge_class(:superseded), do: "g-badge-superseded"
  defp badge_class(:certified), do: "g-badge-certified"
  defp badge_class(:review), do: "g-badge-review"
  defp badge_class(:pending), do: "g-badge-pending"
  defp badge_class(:rejected), do: "g-badge-deprecated"
  defp badge_class(:safe), do: "g-badge-safe"
  defp badge_class(:destructive), do: "g-badge-destructive"
  defp badge_class(:blocked), do: "g-badge-blocked"
  defp badge_class(_), do: "g-badge-pending"

  defp humanize_status(:accepted), do: "accepted"
  defp humanize_status(:proposed), do: "proposed"
  defp humanize_status(:deprecated), do: "deprecated"
  defp humanize_status(:superseded), do: "superseded"
  defp humanize_status(:certified), do: "certified"
  defp humanize_status(:review), do: "in review"
  defp humanize_status(:pending), do: "pending"
  defp humanize_status(:rejected), do: "rejected"
  defp humanize_status(:safe), do: "safe"
  defp humanize_status(:destructive), do: "destructive"
  defp humanize_status(:blocked), do: "blocked"
  defp humanize_status(other), do: to_string(other)

  @doc """
  Renders a 6px status dot.

  ## Examples

      <.g_status_dot status={:active} />
  """
  attr :status, :atom, required: true

  def g_status_dot(assigns) do
    ~H"""
    <div class={["g-dot", dot_class(@status)]}></div>
    """
  end

  defp dot_class(:active), do: "g-dot-active"
  defp dot_class(:blocked), do: "g-dot-blocked"
  defp dot_class(_), do: "g-dot-idle"

  @doc """
  Renders a 3px progress bar.

  ## Attributes

    * `value` - integer 0–100
    * `warn` - boolean, turns the fill amber when true

  ## Examples

      <.g_progress_bar value={91} warn={true} />
  """
  attr :value, :integer, required: true
  attr :warn, :boolean, default: false
  attr :width, :integer, default: 80

  def g_progress_bar(assigns) do
    ~H"""
    <div class="g-progress-track" style={"width:#{@width}px"}>
      <div class={["g-progress-fill", @warn && "warn"]} style={"width:#{@value}%"}></div>
    </div>
    """
  end

  @doc """
  Renders a row of filter pills.

  ## Attributes

    * `options` - list of `{label, value}` tuples
    * `selected` - the currently selected value (matched against option values)
    * `event` - the phx event name to push on click (default "filter")

  ## Examples

      <.g_filter_pills
        options={[{"All", "all"}, {"Accepted", "accepted"}]}
        selected={@active_filter}
      />
  """
  attr :options, :list, required: true
  attr :selected, :string, required: true
  attr :event, :string, default: "filter"
  attr :param, :string, default: "status"

  def g_filter_pills(assigns) do
    ~H"""
    <div class="g-filter-row">
      <button
        :for={{label, value} <- @options}
        class={["g-filter-pill", @selected == value && "active"]}
        phx-click={@event}
        phx-value-status={value}
      >
        {label}
      </button>
    </div>
    """
  end

  @doc """
  Renders the red conflict alert bar.
  Dismissed via a `phx-click` event on the dismiss button.
  """
  attr :conflicts, :list, required: true
  attr :dismiss_event, :string, default: "dismiss_conflict"

  def g_conflict_bar(assigns) do
    ~H"""
    <div :if={@conflicts != []} class="g-conflict-bar">
      <div class="g-conflict-icon">!</div>
      <span>
        <strong>Policy conflict:</strong>
        {length(@conflicts)} proposed ADR(s) conflict with locked decisions — review before accepting.
      </span>
      <button class="g-conflict-dismiss" phx-click={@dismiss_event}>Dismiss</button>
    </div>
    """
  end

  @doc """
  Renders the blue approval alert bar for pending approval requests.
  """
  attr :requests, :list, required: true

  def g_approval_bar(assigns) do
    ~H"""
    <div :if={@requests != []} class="g-approval-bar">
      <svg style="width:14px;height:14px;flex-shrink:0" viewBox="0 0 16 16" fill="none">
        <circle cx="8" cy="8" r="6.5" stroke="currentColor" stroke-width="1.2" />
        <path d="M8 5v3.5h2.5" stroke="currentColor" stroke-width="1.2" stroke-linecap="round" />
      </svg>
      <span>
        <strong>{length(@requests)} approval(s) pending</strong>
        — skill execution suspended awaiting review.
      </span>
    </div>
    """
  end

  @doc """
  Renders a tag input widget. Shows existing tags as removable pills and
  a ghost text input for adding new ones.

  ## Attributes

  - `tags` — list of string tags currently applied
  - `add_event` — the phx-submit event name for adding a tag (default: "add_tag")
  - `remove_event` — the phx-click event name for removing a tag (default: "remove_tag")
  """
  attr :tags, :list, default: []
  attr :add_event, :string, default: "add_tag"
  attr :remove_event, :string, default: "remove_tag"

  def g_tag_input(assigns) do
    ~H"""
    <div class="g-tag-input-wrap">
      <span :for={tag <- @tags} class="g-tag-pill">
        {tag}
        <button type="button" class="g-tag-remove" phx-click={@remove_event} phx-value-tag={tag}>
          ×
        </button>
      </span>
      <input
        type="text"
        name="tag_input"
        id="tag-ghost-input"
        class="g-tag-ghost-input"
        placeholder="Add tag…"
        autocomplete="off"
        phx-keydown={@add_event}
        phx-key="Enter"
        value=""
      />
    </div>
    """
  end

  @doc """
  Renders an inline conflict checker result box. Shows a list of similar
  existing ADRs when the title/decision text matches something already stored.

  ## Attributes

  - `conflicts` — list of maps with keys: `:id`, `:title`, `:similarity_score`
  """
  attr :conflicts, :list, default: []

  def g_conflict_checker(assigns) do
    ~H"""
    <div :if={@conflicts != []} class="g-conflict-checker">
      <div style="font-size:12px;font-weight:600;margin-bottom:8px;color:var(--g-warning,#b45309);">
        Potential conflict with existing decisions
      </div>
      <div :for={c <- @conflicts} class="g-conflict-item">
        <span class="g-conflict-cid">{adr_short_id(c)}</span>
        <span class="g-conflict-desc">{c[:title] || c["title"]}</span>
        <span class="g-conflict-sim">
          {format_similarity(c[:similarity_score] || c["similarity_score"])}
        </span>
      </div>
    </div>
    """
  end

  @doc """
  Renders a live preview card for an ADR being drafted in the multi-step form.

  ## Attributes

  - `params` — map of string-keyed form params
  """
  attr :params, :map, default: %{}

  def g_adr_preview(assigns) do
    ~H"""
    <div class="g-preview-card">
      <div class="g-preview-header">
        <span class="g-preview-label">Preview</span>
        <span :if={@params["status"]} class={"g-badge g-badge-#{@params["status"] || "proposed"}"}>
          {@params["status"] || "proposed"}
        </span>
      </div>
      <div class="g-preview-body">
        <div class="g-preview-title">
          {if @params["title"] && @params["title"] != "",
            do: @params["title"],
            else: "Untitled decision"}
        </div>
        <div :if={@params["module"] && @params["module"] != ""} class="g-preview-meta-row">
          <span class="g-preview-meta-label">Module</span>
          <span>{@params["module"]}</span>
        </div>
        <div :if={@params["author"] && @params["author"] != ""} class="g-preview-meta-row">
          <span class="g-preview-meta-label">Author</span>
          <span>{@params["author"]}</span>
        </div>
        <div
          :if={@params["decision_statement"] && @params["decision_statement"] != ""}
          class="g-preview-section"
        >
          <div class="g-preview-section-label">Decision</div>
          <div class="g-preview-section-body">{@params["decision_statement"]}</div>
        </div>
        <div
          :if={@params["rationale"] && @params["rationale"] != ""}
          class="g-preview-section"
        >
          <div class="g-preview-section-label">Rationale</div>
          <div class="g-preview-section-body">{@params["rationale"]}</div>
        </div>
      </div>
    </div>
    """
  end

  # --- private helpers for components above ---

  defp adr_short_id(c) do
    id = c[:id] || c["id"] || ""
    "ADR-#{String.slice(id, 0, 4) |> String.upcase()}"
  end

  defp format_similarity(nil), do: ""

  defp format_similarity(score) when is_float(score) do
    pct = round(score * 100)
    "#{pct}% match"
  end

  defp format_similarity(score), do: "#{score}"
end
