defmodule GenieosWeb.Components.ImpactGraph do
  @moduledoc """
  Pure SVG function component showing which skills an ADR governs and the
  edge types connecting them. Zero JavaScript. No external layout library.

  Layout (px):
    ADR circle  — cx=80, r=24
    Skill rects — x=200, width=140, height=40
    Bezier CP   — x=152 (midpoint of the gap)
    V-spacing   — 60px per skill
    Top/bottom padding — 30px each

  Edge colors and stroke styles match DESIGN.md §9 edge type tokens.
  """

  use Phoenix.Component

  # ── Edge type colors from DESIGN.md §9 ──────────────────────────────────
  @color_precondition "#ba7517"
  @color_constraint "#888780"
  @color_audit "#185fa5"
  @color_approval "#a32d2d"

  # ── Layout constants ──────────────────────────────────────────────────────
  @adr_cx 80
  @adr_r 24
  @skill_x 200
  @skill_w 140
  @skill_h 40
  @v_spacing 60
  @top_pad 30
  @svg_w 360
  @max_skills 8
  # Control point X for bezier edges = midpoint of (adr_cx + adr_r) and skill_x
  @cp_x div(@adr_cx + @adr_r + @skill_x, 2)

  attr :adr, :map, required: true
  attr :edges, :list, required: true, doc: "Enriched edges from Genieos.Graph.ImpactQuery.run/1"

  def impact_graph(assigns) do
    assigns = prepare(assigns)

    ~H"""
    <div class="g-impact-graph">
      <%!-- Empty state --%>
      <div
        :if={@visible_edges == []}
        class="g-empty-state"
        style="padding:32px 0;text-align:center;font-size:13px;color:var(--g-text-tertiary)"
      >
        No governance edges yet. Add one from the skill page.
      </div>

      <%!-- Graph + legend --%>
      <div :if={@visible_edges != []}>
        <svg
          viewBox={"0 0 #{@svg_w} #{@svg_height}"}
          width={@svg_w}
          height={@svg_height}
          xmlns="http://www.w3.org/2000/svg"
          style="display:block;overflow:visible"
          role="img"
          aria-label={"Governance impact for #{@adr.title}"}
        >
          <%!-- ① Edges — drawn first so skill nodes paint on top --%>
          <g :for={{edge, i} <- Enum.with_index(@visible_edges)}>
            <% skill_cy = @top_pad + i * @v_spacing + div(@skill_h, 2) %>
            <% mid_y = div(@adr_cy + skill_cy, 2) %>
            <% color = edge_color(edge.edge_type) %>
            <% opacity = if edge.enforcement_active, do: "1", else: "0.3" %>
            <path
              class="g-impact-edge"
              d={"M #{@adr_cx + @adr_r} #{@adr_cy} C #{@cp_x} #{@adr_cy}, #{@cp_x} #{skill_cy}, #{@skill_x} #{skill_cy}"}
              stroke={color}
              stroke-width={edge_stroke_width(edge.edge_type)}
              stroke-dasharray={edge_dash(edge.edge_type)}
              stroke-linecap="round"
              fill="none"
              opacity={opacity}
            />
            <%!-- Edge type label at bezier midpoint --%>
            <text
              x={@cp_x}
              y={mid_y - 4}
              font-size="8"
              fill={color}
              text-anchor="middle"
              font-family="monospace"
              opacity={opacity}
            >
              {edge_label(edge.edge_type)}
            </text>
          </g>

          <%!-- ② ADR node — circle colored by status --%>
          <circle
            cx={@adr_cx}
            cy={@adr_cy}
            r={@adr_r}
            fill="var(--g-surface)"
            stroke={adr_status_color(@adr.status)}
            stroke-width="2.5"
          />
          <text
            x={@adr_cx}
            y={@adr_cy - 5}
            font-size="8"
            fill={adr_status_color(@adr.status)}
            text-anchor="middle"
            font-weight="700"
            font-family="monospace"
          >
            ADR
          </text>
          <text
            x={@adr_cx}
            y={@adr_cy + 8}
            font-size="8"
            fill="var(--g-text-secondary)"
            text-anchor="middle"
            font-family="monospace"
          >
            {String.slice(@adr.id, 0, 4) |> String.upcase()}
          </text>

          <%!-- ③ Skill nodes — rectangles, each linking to /skills/:id --%>
          <g :for={{edge, i} <- Enum.with_index(@visible_edges)}>
            <% skill_y = @top_pad + i * @v_spacing %>
            <a href={"/skills/#{edge.skill_id}"}>
              <rect
                x={@skill_x}
                y={skill_y}
                width={@skill_w}
                height={@skill_h}
                rx="5"
                fill="var(--g-surface)"
                stroke="var(--g-border)"
                stroke-width="1"
                style="cursor:pointer"
              />
              <text
                x={@skill_x + 10}
                y={skill_y + 15}
                font-size="10"
                fill="var(--g-text-primary)"
                font-family="monospace"
                font-weight="500"
              >
                {truncate(edge.skill_name, 18)}
              </text>
              <text
                x={@skill_x + 10}
                y={skill_y + 29}
                font-size="9"
                fill="var(--g-text-tertiary)"
                font-family="monospace"
              >
                {to_string(edge.skill_status)}
              </text>
            </a>
          </g>

          <%!-- ④ Overflow indicator when > 8 skills --%>
          <text
            :if={@overflow_count > 0}
            x={@skill_x + div(@skill_w, 2)}
            y={@top_pad + @max_skills * @v_spacing + 14}
            font-size="10"
            fill="var(--g-text-tertiary)"
            text-anchor="middle"
          >
            + {@overflow_count} more
          </text>
        </svg>

        <%!-- ⑤ Legend — one row per edge type present in this graph --%>
        <div class="g-impact-legend">
          <div
            :for={type <- [:precondition, :constraint, :audit, :approval]}
            :if={type in @present_types}
            class="g-impact-legend-item"
          >
            <svg width="28" height="12" viewBox="0 0 28 12" style="flex-shrink:0">
              <line
                x1="0"
                y1="6"
                x2="28"
                y2="6"
                stroke={edge_color(type)}
                stroke-width={edge_stroke_width(type)}
                stroke-dasharray={edge_dash(type)}
                stroke-linecap="round"
              />
            </svg>
            <span style={"color:#{edge_color(type)};font-size:11px;font-family:monospace"}>
              {edge_label(type)}
            </span>
          </div>
        </div>
      </div>
    </div>
    """
  end

  # ── Private helpers ───────────────────────────────────────────────────────

  defp prepare(assigns) do
    visible = Enum.take(assigns.edges, @max_skills)
    overflow = max(0, length(assigns.edges) - @max_skills)
    n = length(visible)

    svg_height =
      if n == 0 do
        80
      else
        @top_pad * 2 + (n - 1) * @v_spacing + @skill_h
      end

    # ADR circle Y = vertical center of the skill fan
    adr_cy =
      if n == 0 do
        40
      else
        @top_pad + div((n - 1) * @v_spacing, 2) + div(@skill_h, 2)
      end

    present_types = visible |> Enum.map(& &1.edge_type) |> Enum.uniq()

    assign(assigns,
      visible_edges: visible,
      overflow_count: overflow,
      svg_height: svg_height,
      svg_w: @svg_w,
      adr_cy: adr_cy,
      adr_cx: @adr_cx,
      adr_r: @adr_r,
      skill_x: @skill_x,
      skill_w: @skill_w,
      skill_h: @skill_h,
      v_spacing: @v_spacing,
      top_pad: @top_pad,
      cp_x: @cp_x,
      max_skills: @max_skills,
      present_types: present_types
    )
  end

  defp edge_color(:precondition), do: @color_precondition
  defp edge_color(:constraint), do: @color_constraint
  defp edge_color(:audit), do: @color_audit
  defp edge_color(:approval), do: @color_approval
  defp edge_color(_), do: @color_constraint

  # DESIGN.md: precondition=2px solid, constraint=1.5px dashed, audit=1px dotted, approval=2px solid
  defp edge_stroke_width(:constraint), do: "1.5"
  defp edge_stroke_width(:audit), do: "1"
  defp edge_stroke_width(_), do: "2"

  defp edge_dash(:constraint), do: "4 3"
  defp edge_dash(:audit), do: "2 2"
  defp edge_dash(_), do: "none"

  defp edge_label(:precondition), do: "precondition"
  defp edge_label(:constraint), do: "constraint"
  defp edge_label(:audit), do: "audit"
  defp edge_label(:approval), do: "approval"
  defp edge_label(t), do: to_string(t)

  defp adr_status_color(:accepted), do: "#1a7f4b"
  defp adr_status_color(:proposed), do: "#ba7517"
  defp adr_status_color(_), do: "#9ca3af"

  defp truncate(str, max_len) when byte_size(str) > max_len,
    do: String.slice(str, 0, max_len) <> "…"

  defp truncate(str, _), do: str
end
