---
name: membrane-framework
description: Work with the Membrane multimedia streaming framework in Elixir. Use this skill whenever the user is building or debugging Membrane pipelines, writing custom Elements, Bins, or Filters, connecting pads, implementing callbacks, handling stream formats or EOS, or asking about Membrane architecture. Load it before writing any code that uses a `membrane_*` package or Boombox. Trigger on any mention of membrane_core, membrane, membrane framework, Membrane.Pipeline, Membrane.Sink, Membrane.Source, Membrane.Filter, Membrane.Endpoint, Membrane.Bin, Membrane.Pad, or multimedia streaming in an Elixir context — even if the user doesn't say "Membrane" explicitly but is clearly working on this codebase.
globs: ["**/*.ex", "**/*.exs"]
alwaysApply: false
---

# Membrane Framework

**Package**: `membrane_core` ~> 1.3 | **Docs**: https://membrane-core.hexdocs.pm/ | **Module index**: https://membrane-core.hexdocs.pm/llms.txt | **Demos**: https://github.com/membraneframework/membrane_demo | **All packages**: [packages_list.md](https://membrane-core.hexdocs.pm/packages_list.md)

## Start With Existing Components

- **When constructing Membrane Pipeline, lean towards using most powerful Membrane Components, which are [Boombox.Bin](https://boombox.hexdocs.pm/llms.txt) and [Membrane.Transcoder](https://membrane-transcoder-plugin.hexdocs.pm/llms.txt), instead of using many smaller plugins**
- **Search for appropriate plugins in [packages_list.md](https://membrane-core.hexdocs.pm/packages_list.md)** before writing one
- **Use `mix hex.info <plugin name>` when you need to check the newest version of a plugin**
- **Linking children** - linked children pads accepted formats must have non-empty intersections; when a link fails, check pad `accepted_format` compatibility first
- **Check input and output pad definitions of elements in `deps/` (use `cat <filename> | grep def_input_pad` and `cat <filename> | grep def_output_pad`) to make sure output pad's `accepted_format` is compatible with `accepted_format` of the input pad which it is linked to.**
- **If the `accepted_format` doesn't match, search for an element which can act as an adapter**

---

## Common Pitfalls

- **Modifying code in `deps/` directory** - never do that
- **Sending a buffer before the stream format** — a source/filter must send `{:stream_format, {pad, format}}` before the first buffer on each output pad, or it crashes with a `Membrane.ElementError`
- **Overriding `handle_stream_format/4` in a filter without forwarding** — the default [`handle_stream_format/4`](https://membrane-core.hexdocs.pm/Membrane.Element.WithInputPads.md) forwards the format downstream; if you override it, you must forward manually or return the `{:stream_format, ...}` action yourself
- **Overriding `handle_end_of_stream/3` in a filter without forwarding** — the default [`handle_end_of_stream/3`](https://membrane-core.hexdocs.pm/Membrane.Element.WithInputPads.md) forwards EOS downstream; overriding without forwarding will stall the pipeline
- **Using `child/2` for an already-spawned child** — `child/2` always spawns a new process; use `get_child/1` to reference an existing one; duplicating a name raises an error
- **Linking static pads outside the spawning spec** — static pads must be linked in the same `spec` that spawns the component; a component spawned with an unlinked static pad raises a `Membrane.ParentError`
- **Producing data before `handle_playing/2`** — pads are not ready until `:playing`; don't send buffers from `handle_setup/2`
- **Heavy work in `handle_init/2`** — `handle_init` is synchronous and blocks the parent; move file I/O, network connections, etc. to `handle_setup/2`
- **Returning non-spec actions from `handle_init/2`** — we recommend to return only `:spec` action from this callback.
- **Not wiring a dynamic bin pad in `handle_pad_added/3`** — a dynamic bin pad (input or output) must be connected to an internal child within 5 seconds or a `Membrane.LinkError` is raised

---

## How to Approach Tasks

- **New component** — when no existing plugin has it (see [Start With Existing Components](#start-with-existing-components)), identify subtype (Source/Filter/Sink/Endpoint/Bin), define pads, implement required callbacks (`handle_buffer/4` for filters/sinks, `handle_demand/5` for manual-flow sources)
- **Generating boilerplate** — use `mix membrane.gen.filter MyApp.MyFilter`, `mix membrane.gen.source`, `mix membrane.gen.sink`, `mix membrane.gen.endpoint`, `mix membrane.gen.bin`, `mix membrane.gen.pipeline` instead of writing component skeletons by hand
- **Choosing element subtype** — prefer `Filter` for transformations (has sensible defaults for stream_format forwarding); use `Endpoint` only when output is unrelated to input (e.g. a UDP Endpoint); use `Source`/`Sink` for pure producers/consumers
- **Flow control** — default to `:auto` on input pads and Filters' output pads; only use `:manual` when you need fine-grained backpressure control; output pads of Sources/Endpoints can't be `:auto` and need `:manual` (with `handle_demand/5`) or `:push`. Almost the only use case of `:push` are output pads of Sources/Endpoints that cannot control when they produce data, e.g. UDP Source/Endpoint.
- **Pipeline topology** — use the ChildrenSpec DSL (`child/2`, `get_child/1`, `via_in/2`, `via_out/2`) (more info: [Membrane.ChildrenSpec](https://membrane-core.hexdocs.pm/Membrane.ChildrenSpec.md))
- **Static vs dynamic topology** — return `spec:` from `handle_init/2` for static pipelines; return additional `spec:` actions from any callback (e.g. `handle_child_notification/4`) to grow the topology at runtime
- **Naming children** — use atoms (`:source`) for singletons, tuples (`{:decoder, track_id}`) for multi-instance children of the same type
- **Detecting pipeline completion** — implement `handle_element_end_of_stream/4` in the pipeline to know when a sink's input pad received EOS; then return `{[terminate: :normal], state}` (doesn't work if sink is a Membrane.Bin - then expect a custom message from the bin in `handle_child_notification` callback instead, if the bin sends it)
- **Dynamic tracks** (demuxers, variable inputs) — use the Dynamic Pads Pattern below
- **Crash isolation** — group children with `{spec, group: <name>, crash_group_mode: :temporary}`; handle recovery in `handle_crash_group_down/3`; see [Crash Groups guide](https://membrane-core.hexdocs.pm/crash_groups.md)
- **Callback context** — every callback receives `ctx`; Pipelines and Bins have `ctx.children`, Elements and Bins have `ctx.pads`, all of them have `ctx.playback`; `handle_crash_group_down/3` also has `ctx.members`, `ctx.crash_initiator` and `ctx.crash_reason`; `handle_child_terminated/3` also has `ctx.exit_reason`, `ctx.group_name` and `ctx.crash_initiator`; see [Pipeline.CallbackContext](https://membrane-core.hexdocs.pm/Membrane.Pipeline.CallbackContext.md), [Bin.CallbackContext](https://membrane-core.hexdocs.pm/Membrane.Bin.CallbackContext.md), [Element.CallbackContext](https://membrane-core.hexdocs.pm/Membrane.Element.CallbackContext.md)
- **Logging** — utilize `Membrane.Logger` instead of `Logger` in Membrane components; it prepends component path and name to log messages. Requires `require Membrane.Logger` in the module before calling any logging functions.
- **Inserting debug probes** — add `child(:probe, %Membrane.Debug.Filter{handle_buffer: &IO.inspect(&1, label: :buffer)})` between any two elements to log buffers without changing pipeline logic. You can use different logging functions than `IO.inspect/2`. More info: [Membrane.Debug.Filter](https://membrane-core.hexdocs.pm/Membrane.Debug.Filter.md).

---

## Architecture

```
Pipeline
├── Element (Source/Filter/Sink/Endpoint)  ← leaf, processes data
├── Bin                                     ← dual role: parent (has children) + child (has pads)
│   ├── Element
│   └── Bin                                ← bins nest arbitrarily deep
└── ...
```

| Type | Parent | Child | Has Pads |
|------|--------|-------|----------|
| **Pipeline** | yes | no | no |
| **Bin** | yes | yes | yes |
| **Element** | no | yes | yes |

Element subtypes: **Source** (output only) · **Filter** (in + out, output is transformed input) · **Sink** (input only) · **Endpoint** (in + out, but output might be not related to input)

---

## Pads

Defined on Elements and Bins (not Pipelines) using `def_input_pad/2` (`Membrane.Element.WithInputPads`) and `def_output_pad/2` (`Membrane.Element.WithOutputPads`):

```elixir
def_input_pad :input, accepted_format: _any
def_output_pad :output, accepted_format: Membrane.RawAudio, flow_control: :auto # Filters only; Sources/Endpoints need :manual or :push
```

- **Availability**: `:always` (static, one instance, referenced by atom) or `:on_request` (dynamic, reference via `Pad.ref(:name, id)`)
- **Flow control**: `:auto` (framework manages demand — preferred; not allowed on output pads of Sources/Endpoints), `:manual` (explicit via `:demand`/`:redemand`), `:push` (no demand, risk of overflow)
- One input pad ↔ one output pad only; pads must have compatible `accepted_format`
- Default pad names `:input`/`:output` allow omitting `via_in`/`via_out` in specs
- **`accepted_format` matching syntax**: `_any` (accept anything) · `Membrane.RawAudio` (any struct of that type) · `%Membrane.RawAudio{channels: 2}` (match specific fields) · `%Membrane.RemoteStream{}` (unknown/unparsed stream). `any_of(pattern1, pattern2, ...)` matches if any pattern matches. 
- **Full pads guide** (static vs dynamic, bin pads, lifecycle): [Everything about pads](https://membrane-core.hexdocs.pm/pads.md)

---

## Component Lifecycle

```
handle_init/2      sync, blocks parent — parse opts, return initial spec
handle_setup/2     async — heavy init (open files, connect services)
                   return {[setup: :incomplete], state} to delay :playing
handle_pad_added/3 fires for dynamic pads linked in the same spec
handle_playing/2   component is ready — start producing/consuming data
```

All components spawned in the same `:spec` action enter `:playing` together (they synchronize to the slowest setup). Elements and Bins wait for their parent before `handle_playing/2`.

Full lifecycle guide: [Lifecycle of Membrane Components](https://membrane-core.hexdocs.pm/components_lifecycle.md)

---

## Pipeline & Bin DSL (ChildrenSpec)

```elixir
# Linear chain — child/2 spawns a new named child
child(:source, %Membrane.File.Source{location: "input.mp4"})
|> child(:filter, MyFilter)
|> child(:sink, %Membrane.File.Sink{location: "out.raw"})

# Explicit pad names (required for non-default names or dynamic pads)
get_child(:demuxer)
|> via_out(Pad.ref(:output, track_id))
|> via_in(:video_input)
|> child(:decoder, Membrane.H264.FFmpeg.Decoder)

# Link to an already-existing child
get_child(:existing_filter) |> child(:new_sink, MySink)

# Inside a Bin — bin_input/bin_output connect the bin's own pads to internal children
bin_input(:input) |> child(:filter, MyFilter) |> bin_output(:output)

# Crash group — all children in the spec share the group; a crash in any terminates all
{child(:source, Source) |> child(:sink, Sink), group: :my_group, crash_group_mode: :temporary}
```

**Bin pad wiring rules:**
- `bin_input(pad_ref)` / `bin_output(pad_ref)` are the interior side of the bin's own pads
- Dynamic bin pads (input and output) **must** be wired inside `handle_pad_added/3` within 5 seconds or a `Membrane.LinkError` is raised
- Linking to a bin actually links directly to the inner component (no extra message hop)

---

## Dynamic Pads Pattern

The standard approach for variable-track streams (e.g. MP4 demuxers):

```elixir
# 1. Spawn source + demuxer; demuxer hasn't identified tracks yet
def handle_init(_ctx, state) do
  {[spec: child(:source, Source) |> child(:demuxer, Demuxer)], state}
end

# 2. Demuxer notifies parent once tracks are known
def handle_child_notification({:new_tracks, tracks}, :demuxer, _ctx, state) do
  spec = Enum.map(tracks, fn {id, _fmt} ->
    get_child(:demuxer)
    |> via_out(Pad.ref(:output, id))
    |> child({:decoder, id}, Decoder)
    |> child({:sink, id}, Sink)
  end)
  {[spec: spec], state}
end

# 3. Your clauses replace the default callback, so other notifications need a catch-all
def handle_child_notification(_notification, _child, _ctx, state), do: {[], state}
```

---

## Testing

```elixir
import Membrane.ChildrenSpec
import Membrane.Testing.Assertions
alias Membrane.Testing

pipeline = Testing.Pipeline.start_link_supervised!(spec: [
  child(:source, %Testing.Source{output: [<<1, 2, 3>>, <<4, 5, 6>>]})
  |> child(:sink, Testing.Sink)
])

assert_sink_buffer(pipeline, :sink, %Membrane.Buffer{payload: <<1, 2, 3>>})
assert_start_of_stream(pipeline, :sink)
assert_end_of_stream(pipeline, :sink)
```

- `Testing.DynamicSource` — like `Testing.Source` but with a dynamic output pad

---

## Built-in Utility Elements

| Module | Purpose |
|--------|---------|
| `Membrane.Funnel` | Multiple inputs → one output |
| `Membrane.Tee` | One input → multiple outputs |
| `Membrane.Connector` | Connect dynamic pads with internal buffering |
| `Membrane.Testing.Source` | Inject buffers into a pipeline in tests |
| `Membrane.Testing.Sink` | Capture and assert on buffers in tests |
| `Membrane.Debug.Filter` | Log/inspect buffers flowing through pipeline |
| `Membrane.Debug.Sink` | Log/inspect buffers at pipeline end |
| `Membrane.FilterAggregator` | It is deprecated, just don't use it |

---

## Timing

All timestamps are `Membrane.Time.t()`. It is integer nanoseconds under the hood, but don't use this information, because it is a part of the private API. However, keep in mind you can perform operations on `Membrane.Time.t()` using `+` or `-` operators. Helpers: `Membrane.Time.seconds/1`, `Membrane.Time.milliseconds/1`, `Membrane.Time.microseconds/1`, etc. Timers started with `:start_timer` action fire `handle_tick/3`.

More info: [Membrane.Time](https://membrane-core.hexdocs.pm/Membrane.Time.md), [Timestamps guide](https://membrane-core.hexdocs.pm/timestamps.md).

---

## Actions

Actions are returned from callbacks as `{[action_list], state}`. Full reference by component type:

- [Membrane.Element.Action](https://membrane-core.hexdocs.pm/Membrane.Element.Action.md) — buffers, stream_format, events, EOS, demand, timers, notify_parent, setup, terminate
- [Membrane.Bin.Action](https://membrane-core.hexdocs.pm/Membrane.Bin.Action.md) — spec, remove_children, remove_link, notify_parent, notify_child, timers, setup, terminate
- [Membrane.Pipeline.Action](https://membrane-core.hexdocs.pm/Membrane.Pipeline.Action.md) — spec, remove_children, remove_link, notify_child, timers, setup, reply, terminate

---

## Key Modules

| Module | Purpose |
|--------|---------|
| [`Membrane.Pipeline`](https://membrane-core.hexdocs.pm/Membrane.Pipeline.md) | Pipeline behaviour & all callbacks |
| [`Membrane.Pipeline.Action`](https://membrane-core.hexdocs.pm/Membrane.Pipeline.Action.md) | Pipeline action type specs |
| [`Membrane.Bin`](https://membrane-core.hexdocs.pm/Membrane.Bin.md) | Bin behaviour & all callbacks |
| [`Membrane.Bin.Action`](https://membrane-core.hexdocs.pm/Membrane.Bin.Action.md) | Bin action type specs |
| [`Membrane.Element.Base`](https://membrane-core.hexdocs.pm/Membrane.Element.Base.md) | Shared element callbacks |
| [`Membrane.Element.WithInputPads`](https://membrane-core.hexdocs.pm/Membrane.Element.WithInputPads.md) | `handle_buffer/4`, `handle_stream_format/4`, `handle_end_of_stream/3` |
| [`Membrane.Element.WithOutputPads`](https://membrane-core.hexdocs.pm/Membrane.Element.WithOutputPads.md) | `handle_demand/5` |
| [`Membrane.Element.Action`](https://membrane-core.hexdocs.pm/Membrane.Element.Action.md) | Element action type specs |
| [`Membrane.Pad`](https://membrane-core.hexdocs.pm/Membrane.Pad.md) | Pad definitions, `Pad.ref/2` |
| [`Membrane.Buffer`](https://membrane-core.hexdocs.pm/Membrane.Buffer.md) | Buffer struct |
| [`Membrane.ChildrenSpec`](https://membrane-core.hexdocs.pm/Membrane.ChildrenSpec.md) | Topology DSL |

---

## Callback Reference

Callbacks are documented in the relevant behaviour modules:

- [Membrane.Pipeline](https://membrane-core.hexdocs.pm/Membrane.Pipeline.md) — `handle_init`, `handle_setup`, `handle_playing`, `handle_call`, `handle_child_notification`, `handle_child_terminated`, `handle_crash_group_down`, `handle_element_end_of_stream`, etc.
- [Membrane.Bin](https://membrane-core.hexdocs.pm/Membrane.Bin.md) — same as Pipeline without `handle_call`, plus `handle_pad_added`, `handle_pad_removed`, `handle_parent_notification`
- [Membrane.Element.Base](https://membrane-core.hexdocs.pm/Membrane.Element.Base.md) — callbacks common to all elements: `handle_init`, `handle_setup`, `handle_playing`, `handle_pad_added`, `handle_pad_removed`, `handle_parent_notification`, `handle_event`, `handle_info`, `handle_tick`
- [Membrane.Element.WithInputPads](https://membrane-core.hexdocs.pm/Membrane.Element.WithInputPads.md) — `handle_buffer`, `handle_stream_format`, `handle_start_of_stream`, `handle_end_of_stream`
- [Membrane.Element.WithOutputPads](https://membrane-core.hexdocs.pm/Membrane.Element.WithOutputPads.md) — `handle_demand`
- [Membrane.Source](https://membrane-core.hexdocs.pm/Membrane.Source.md), [Membrane.Filter](https://membrane-core.hexdocs.pm/Membrane.Filter.md), [Membrane.Sink](https://membrane-core.hexdocs.pm/Membrane.Sink.md), [Membrane.Endpoint](https://membrane-core.hexdocs.pm/Membrane.Endpoint.md) — combine the above with default implementations
