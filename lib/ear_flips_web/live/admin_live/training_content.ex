defmodule EarFlipsWeb.AdminLive.TrainingContent do
  use EarFlipsWeb, :live_view

  alias EarFlips.Training

  @per_page 50
  @default_collection_slug "master_pack"

  @impl true
  def mount(_params, _session, socket) do
    collections = Training.list_packs()

    {:ok,
     socket
     |> assign(:page_title, "Training content")
     |> assign(:collections, collections)}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    collection = selected_collection(socket.assigns.collections, params["collection_slug"])
    selected_category = valid_category(collection, present(params["category"]))
    query = present(params["q"]) || ""
    filtered_prompts = filter_prompts(collection.cards, selected_category, query)
    page_count = page_count(filtered_prompts, @per_page)
    page = params |> parse_page() |> clamp_page(page_count)
    visible_prompts = paginate(filtered_prompts, page, @per_page)
    filter_form = to_form(%{"q" => query}, as: :filters)

    {:noreply,
     socket
     |> assign(:collection, collection)
     |> assign(:selected_category, selected_category)
     |> assign(:query, query)
     |> assign(:filter_form, filter_form)
     |> assign(:category_counts, category_counts(collection))
     |> assign(:filtered_prompts, filtered_prompts)
     |> assign(:visible_prompts, visible_prompts)
     |> assign(:page, page)
     |> assign(:page_count, page_count)
     |> assign(:per_page, @per_page)}
  end

  @impl true
  def handle_event("search", %{"filters" => filters}, socket) do
    {:noreply,
     push_patch(socket,
       to:
         training_content_path(
           socket.assigns.collection.slug,
           socket.assigns.selected_category,
           present(filters["q"]) || "",
           1
         )
     )}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active_section={:training_content}>
      <section id="training-content-browser" class="space-y-6">
        <div class="flex flex-col gap-3 sm:flex-row sm:items-end sm:justify-between">
          <div>
            <p class="text-sm font-medium text-base-content/60">Admin</p>
            <h1 class="text-3xl font-semibold tracking-tight text-base-content">Training content</h1>
          </div>

          <div
            id="training-content-summary"
            class="grid grid-cols-3 gap-2 rounded-lg border border-base-content/10 bg-base-100 p-2 text-center shadow-sm"
          >
            <div class="px-3 py-2">
              <p class="text-xs font-medium uppercase text-base-content/50">Collections</p>
              <p class="text-lg font-semibold">{length(@collections)}</p>
            </div>
            <div class="px-3 py-2">
              <p class="text-xs font-medium uppercase text-base-content/50">Categories</p>
              <p class="text-lg font-semibold">{length(@collection.categories)}</p>
            </div>
            <div class="px-3 py-2">
              <p class="text-xs font-medium uppercase text-base-content/50">Prompts</p>
              <p class="text-lg font-semibold">{length(@collection.cards)}</p>
            </div>
          </div>
        </div>

        <div class="grid gap-6 lg:grid-cols-[18rem_1fr]">
          <aside
            id="training-collection-list"
            class="rounded-lg border border-base-content/10 bg-base-100 p-4 shadow-sm"
          >
            <div class="mb-3">
              <h2 class="text-sm font-semibold uppercase tracking-wide text-base-content/50">
                Collections
              </h2>
            </div>

            <div class="space-y-2">
              <.link
                :for={collection <- @collections}
                id={"training-collection-#{collection.slug}"}
                patch={~p"/training-content/#{collection.slug}"}
                aria-current={collection.slug == @collection.slug && "page"}
                class={[
                  "block rounded-md px-3 py-2 transition-colors",
                  collection.slug == @collection.slug &&
                    "bg-base-content text-base-100",
                  collection.slug != @collection.slug &&
                    "hover:bg-base-200"
                ]}
              >
                <span class="flex items-center justify-between gap-3">
                  <span class="text-sm font-semibold">{collection.title}</span>
                  <span class={[
                    "rounded-full px-2 py-0.5 text-xs font-semibold",
                    collection.slug == @collection.slug && "bg-base-100/15 text-base-100",
                    collection.slug != @collection.slug && "bg-base-200 text-base-content/65"
                  ]}>
                    {length(collection.cards)}
                  </span>
                </span>
                <span class={[
                  "mt-1 block text-xs",
                  collection.slug == @collection.slug && "text-base-100/70",
                  collection.slug != @collection.slug && "text-base-content/50"
                ]}>
                  {length(collection.categories)} categories
                </span>
              </.link>
            </div>
          </aside>

          <section id="training-content-workspace" class="space-y-4">
            <div class="rounded-lg border border-base-content/10 bg-base-100 p-4 shadow-sm">
              <div class="flex flex-col gap-4 xl:flex-row xl:items-start xl:justify-between">
                <div>
                  <h2 class="text-xl font-semibold text-base-content">{@collection.title}</h2>
                  <p class="mt-1 max-w-3xl text-sm leading-6 text-base-content/65">
                    {@collection.description}
                  </p>
                </div>

                <.form
                  for={@filter_form}
                  id="training-content-search"
                  phx-change="search"
                  class="w-full xl:w-80"
                >
                  <.input
                    field={@filter_form[:q]}
                    type="search"
                    placeholder="Search prompts and hints"
                    autocomplete="off"
                  />
                </.form>
              </div>

              <nav
                id="training-category-list"
                aria-label="Training categories"
                class="mt-4 flex flex-wrap gap-2"
              >
                <.link
                  id="training-category-all"
                  patch={training_content_path(@collection.slug, nil, @query, 1)}
                  aria-current={is_nil(@selected_category) && "page"}
                  class={category_filter_class(is_nil(@selected_category))}
                >
                  All <span class="ml-1 text-xs opacity-70">{length(@collection.cards)}</span>
                </.link>

                <.link
                  :for={category <- @collection.categories}
                  id={"training-category-#{category.slug}"}
                  patch={training_content_path(@collection.slug, category.slug, @query, 1)}
                  aria-current={@selected_category == category.slug && "page"}
                  class={category_filter_class(@selected_category == category.slug)}
                >
                  {category.name}
                  <span class="ml-1 text-xs opacity-70">
                    {Map.get(@category_counts, category.slug, 0)}
                  </span>
                </.link>
              </nav>
            </div>

            <section
              id="training-prompt-list"
              class="overflow-hidden rounded-lg border border-base-content/10 bg-base-100 shadow-sm"
            >
              <div class="flex flex-col gap-2 border-b border-base-content/10 px-4 py-3 sm:flex-row sm:items-center sm:justify-between">
                <div>
                  <h2 class="font-semibold text-base-content">Prompts</h2>
                  <p id="training-prompt-result-count" class="text-sm text-base-content/60">
                    {pagination_summary(@filtered_prompts, @page, @per_page)}
                  </p>
                </div>

                <.link
                  :if={@query != "" or @selected_category}
                  id="training-clear-filters"
                  patch={~p"/training-content/#{@collection.slug}"}
                  class="text-sm font-medium text-base-content/70 hover:text-base-content"
                >
                  Clear filters
                </.link>
              </div>

              <div
                :if={@visible_prompts == []}
                id="training-prompt-empty"
                class="px-4 py-12 text-center"
              >
                <p class="font-medium text-base-content">No prompts match these filters.</p>
                <p class="mt-1 text-sm text-base-content/60">
                  Try a broader search or another category.
                </p>
              </div>

              <div class="divide-y divide-base-content/10">
                <article
                  :for={prompt <- @visible_prompts}
                  id={"training-prompt-#{prompt.id}"}
                  class="grid gap-3 px-4 py-4 transition-colors hover:bg-base-200/40 md:grid-cols-[4rem_1fr_12rem]"
                >
                  <div class="text-sm font-semibold tabular-nums text-base-content/45">
                    {prompt.position}
                  </div>

                  <div class="min-w-0 space-y-2">
                    <p id={"training-prompt-text-#{prompt.id}"} class="font-medium leading-6">
                      {prompt.prompt_text}
                    </p>
                    <p
                      :if={prompt.hint_text}
                      id={"training-prompt-hint-#{prompt.id}"}
                      class="text-sm leading-6 text-base-content/65"
                    >
                      {prompt.hint_text}
                    </p>
                    <div class="flex flex-wrap gap-1.5">
                      <span
                        :for={type <- prompt.learning_types}
                        class="rounded-full bg-base-200 px-2 py-0.5 text-xs font-medium text-base-content/70"
                      >
                        {type}
                      </span>
                      <span class={[
                        "rounded-full px-2 py-0.5 text-xs font-medium",
                        prompt.sensitivity == "sensitive" &&
                          "bg-error/10 text-error",
                        prompt.sensitivity != "sensitive" &&
                          "bg-success/10 text-success"
                      ]}>
                        {prompt.sensitivity}
                      </span>
                    </div>
                  </div>

                  <div class="space-y-1 text-sm text-base-content/60 md:text-right">
                    <p>{category_name(@collection.categories, prompt.category)}</p>
                    <p :if={prompt.metadata["source_uuid"]} class="font-mono text-xs">
                      {short_id(prompt.metadata["source_uuid"])}
                    </p>
                  </div>
                </article>
              </div>

              <div
                :if={@page_count > 1}
                id="training-prompt-pagination"
                class="flex flex-col gap-3 border-t border-base-content/10 bg-base-200/40 px-4 py-3 text-sm text-base-content/65 sm:flex-row sm:items-center sm:justify-between"
              >
                <p>Page {@page} of {@page_count}</p>

                <nav aria-label="Prompt pages" class="flex items-center gap-1">
                  <.link
                    id="training-page-previous"
                    patch={
                      training_content_path(
                        @collection.slug,
                        @selected_category,
                        @query,
                        max(@page - 1, 1)
                      )
                    }
                    aria-disabled={@page == 1}
                    class={pagination_link_class(@page == 1)}
                  >
                    Previous
                  </.link>

                  <.link
                    :for={page_number <- pagination_window(@page, @page_count)}
                    id={"training-page-#{page_number}"}
                    patch={
                      training_content_path(
                        @collection.slug,
                        @selected_category,
                        @query,
                        page_number
                      )
                    }
                    aria-current={page_number == @page && "page"}
                    class={pagination_link_class(page_number == @page)}
                  >
                    {page_number}
                  </.link>

                  <.link
                    id="training-page-next"
                    patch={
                      training_content_path(
                        @collection.slug,
                        @selected_category,
                        @query,
                        min(@page + 1, @page_count)
                      )
                    }
                    aria-disabled={@page == @page_count}
                    class={pagination_link_class(@page == @page_count)}
                  >
                    Next
                  </.link>
                </nav>
              </div>
            </section>
          </section>
        </div>
      </section>
    </Layouts.app>
    """
  end

  defp selected_collection(collections, nil) do
    Enum.find(collections, &(&1.slug == @default_collection_slug)) || List.first(collections)
  end

  defp selected_collection(collections, slug) do
    Enum.find(collections, &(&1.slug == slug)) || List.first(collections)
  end

  defp valid_category(_collection, nil), do: nil

  defp valid_category(collection, category) do
    if Enum.any?(collection.categories, &(&1.slug == category)), do: category
  end

  defp filter_prompts(prompts, category, query) do
    normalized_query = normalize(query)

    prompts
    |> Enum.filter(fn prompt ->
      category_match? = is_nil(category) or prompt.category == category
      query_match? = normalized_query == "" or prompt_matches_query?(prompt, normalized_query)

      category_match? and query_match?
    end)
  end

  defp prompt_matches_query?(prompt, query) do
    [
      prompt.prompt_text,
      prompt.hint_text,
      prompt.category,
      prompt.metadata["source_uuid"],
      prompt.metadata["notes"]
    ]
    |> Enum.any?(&(normalize(&1) =~ query))
  end

  defp category_counts(collection) do
    collection.cards
    |> Enum.frequencies_by(& &1.category)
  end

  defp paginate(prompts, page, per_page) do
    prompts
    |> Enum.drop((page - 1) * per_page)
    |> Enum.take(per_page)
  end

  defp page_count([], _per_page), do: 1
  defp page_count(prompts, per_page), do: ceil(length(prompts) / per_page)

  defp parse_page(%{"page" => page}) when is_binary(page) do
    case Integer.parse(page) do
      {page, ""} when page > 0 -> page
      _ -> 1
    end
  end

  defp parse_page(_params), do: 1

  defp clamp_page(page, page_count) when page > page_count, do: page_count
  defp clamp_page(page, _page_count) when page < 1, do: 1
  defp clamp_page(page, _page_count), do: page

  defp pagination_summary([], _page, _per_page), do: "No matching prompts"

  defp pagination_summary(prompts, page, per_page) do
    first = (page - 1) * per_page + 1
    last = min(page * per_page, length(prompts))

    "Showing #{first}-#{last} of #{length(prompts)} matching prompts"
  end

  defp category_name(categories, slug) do
    case Enum.find(categories, &(&1.slug == slug)) do
      nil -> slug
      category -> category.name
    end
  end

  defp training_content_path(collection_slug, category, query, page) do
    params =
      %{}
      |> put_query_param("category", category)
      |> put_query_param("q", query)
      |> put_page_param(page)

    if params == %{} do
      ~p"/training-content/#{collection_slug}"
    else
      ~p"/training-content/#{collection_slug}?#{params}"
    end
  end

  defp put_query_param(params, _key, nil), do: params
  defp put_query_param(params, _key, ""), do: params
  defp put_query_param(params, key, value), do: Map.put(params, key, value)

  defp put_page_param(params, page) when page in [nil, 1], do: params
  defp put_page_param(params, page), do: Map.put(params, "page", page)

  defp category_filter_class(active?) do
    [
      "rounded-full px-3 py-1.5 text-sm font-medium transition-colors",
      active? && "bg-base-content text-base-100",
      !active? && "bg-base-200 text-base-content/70 hover:bg-base-300 hover:text-base-content"
    ]
  end

  defp pagination_window(_page, page_count) when page_count <= 5, do: Enum.to_list(1..page_count)

  defp pagination_window(page, page_count) do
    first = max(min(page - 2, page_count - 4), 1)
    Enum.to_list(first..(first + 4))
  end

  defp pagination_link_class(active_or_disabled?) do
    [
      "rounded px-3 py-1.5 font-medium transition-colors",
      active_or_disabled? && "bg-base-content text-base-100",
      !active_or_disabled? && "bg-base-100 text-base-content/70 hover:text-base-content"
    ]
  end

  defp short_id(id) when is_binary(id), do: String.slice(id, 0, 8)
  defp short_id(_id), do: nil

  defp present(nil), do: nil

  defp present(value) when is_binary(value) do
    case String.trim(value) do
      "" -> nil
      value -> value
    end
  end

  defp normalize(nil), do: ""
  defp normalize(value) when is_binary(value), do: value |> String.downcase() |> String.trim()
end
