---
name: membrane-framework
description: Work with the Membrane multimedia streaming framework in Elixir. Use this skill whenever the user is building or debugging Membrane pipelines, writing custom Elements, Bins, or Filters, connecting pads, implementing callbacks, handling stream formats or EOS, or asking about Membrane architecture. Load it before writing any code that uses a `membrane_*` package or Boombox. Trigger on any mention of membrane_core, membrane, membrane framework, Membrane.Pipeline, Membrane.Sink, Membrane.Source, Membrane.Filter, Membrane.Endpoint, Membrane.Bin, Membrane.Pad, or multimedia streaming in an Elixir context — even if the user doesn't say "Membrane" explicitly but is clearly working on this codebase.
globs: ["**/*.ex", "**/*.exs"]
alwaysApply: false
---

# Membrane Framework

**Package**: `membrane_core` ~> 1.3 | **Docs**: https://membrane-core.hexdocs.pm/ | **Module index**: https://membrane-core.hexdocs.pm/llms.txt | **Demos**: https://github.com/membraneframework/membrane_demo | **All packages**: [packages_list.md](https://membrane-core.hexdocs.pm/packages_list.md)

## Start With Existing Components

- **Start with Boombox when the task is to receive, convert or send media in common formats** — the `boombox` package (`{:boombox, "~> 0.3"}`) reads and writes files (MP4, MP3, WAV, AAC, Ogg, IVF, H264, H265), HLS, WebRTC/WHIP, RTP and SRT, reads RTMP and RTSP, and adds the parsers, decoders and encoders itself, so it replaces a chain of many smaller plugins ([docs](https://boombox.hexdocs.pm/llms.txt))
  - When nothing has to happen between input and output, you need no pipeline: `Boombox.run(input: "rtmp://localhost:5432", output: "index.m3u8")`
  - When your own elements process the stream, use `Boombox.Bin` as the source or the sink of your pipeline and write only the part in between:

    ```elixir
    child(:boombox, %Boombox.Bin{input: "input.mp4"})
    |> via_out(:output, options: [kind: :audio])
    |> child(:my_filter, MyFilter)
    |> child(:sink, MySink)
    ```

    As a sink it takes `output:` and pads linked with `via_in(:input, options: [kind: :video])`. One `Boombox.Bin` is either a source or a sink, never both
  - Boombox has few options per endpoint. Build the chain from plugins only when the task needs something Boombox can't set (e.g. the HLS segment duration)
- **Changing the codec or raw format of a stream** — use [Membrane.Transcoder](https://membrane-transcoder-plugin.hexdocs.pm/llms.txt) (`membrane_transcoder_plugin`) instead of chaining a decoder, a converter and an encoder yourself; it transcodes only when the input differs from the requested format. Its options differ between versions, so read its moduledoc in `deps/`
- **Search for appropriate plugins in [packages_list.md](https://membrane-core.hexdocs.pm/packages_list.md)** before writing an element. Plugins with native code (FFmpeg, MAD, FDK AAC, Lame, ...) download precompiled libraries when they compile (macOS and Linux), so they need neither a system FFmpeg nor the `ffmpeg` CLI — use them instead of writing your own resampler, parser or converter
- **Plugin versions** — `mix hex.info <package>` shows the newest version and marks retired releases; a retired package has a successor in [packages_list.md](https://membrane-core.hexdocs.pm/packages_list.md) (e.g. `membrane_h264_plugin` → `membrane_h26x_plugin`). Add only the plugins you use directly to `mix.exs` and let Hex resolve the packages they depend on; pinning the newest version of each often ends in `Hex dependency resolution failed`
- **Linking children** - linked children pads accepted formats must have non-empty intersections
- **Reading a plugin's API** — don't guess file paths in `deps/`, they rarely match the package or module name. Run `grep -rnE -A6 "^defmodule|def_input_pad|def_output_pad|def_options" deps/<package>/lib` to get modules, pads and options at once, then make sure the output pad's `accepted_format` is compatible with the `accepted_format` of the input pad it is linked to
- **If the `accepted_format` doesn't match, search for an element which can act as an adapter.** Typical cases: `Membrane.File.Source` emits `%Membrane.RemoteStream{}`, and decoders and muxers usually expect a parsed stream, so put a parser in front (`Membrane.H264.Parser`, `Membrane.AAC.Parser`, `Membrane.RawAudioParser`); encoders often accept one raw format only, so put a converter in front (e.g. `Membrane.FFmpeg.SWResample.Converter` for sample rate, sample format and channels)

---

## Working Method

- **Defaults first** — link plugin elements with their default options and check the output before you set an option or write your own replacement. A non-default option or your own segmenter, resampler or file writer is justified only by a failure you saw with the defaults
- **Read the README and the moduledoc before the source** — `deps/<package>/README.md` and the element's `@moduledoc` usually show the whole element chain and the options. Read implementation files only when these don't answer your question
- **Verifying media output** — a file that exists and has the right duration can still be broken. Decode it end to end (`ffmpeg -v error -i <output> -f null -` must print nothing) and compare frame count, first and last timestamps and the audio/video start offset with the input (`ffprobe -show_entries packet=pts_time,flags`). Do it again after every change of muxer or segment options
- **Write tests that can fail** — assert on buffers: their payloads, count and timestamps (`assert_sink_buffer/3`). A test that only checks the stream format, the end of stream or that a module is loaded passes with broken processing too
- **Verify after the last change** — rerun the tests and the output check after your final edit, and report only what you ran
- **Give every run a time limit** — a pipeline that never gets an end of stream runs forever. In a script, monitor the pipeline and wait with `receive do {:DOWN, ...} -> :ok after 30_000 -> System.halt(1) end`; don't chain such a run with other commands
- **Prefer auto flow control and small elements** — before you write one element with manual demands and its own queue, check whether filters with auto flow control and the built-in elements (`Membrane.Funnel`, `Membrane.Tee`) do the job
- **Keep timestamps right in your own filter** — an output buffer takes `pts`, `dts` and `metadata` from the input its payload comes from. `%{buffer | payload: new}` is right only when one input buffer gives one output buffer; compute the timestamps when you merge or split buffers, and don't send buffers with an empty payload
- **Use the public API only** — no `Membrane.Core.*` and no plugin modules with `@moduledoc false`. In tests use `Membrane.Testing.Assertions` instead of matching the raw messages of `Membrane.Testing.Pipeline`

---

## Project Setup

- **Formatter** — put `import_deps: [:membrane_core]` in `.formatter.exs`; without it `mix format` adds parentheses to `def_input_pad`, `def_output_pad` and `def_options`
- **Log level** — Membrane logs a lot on the `:debug` level, which buries test results and errors. Put `config :logger, level: String.to_existing_atom(System.get_env("LOG_LEVEL", "info"))` in `config/config.exs`: runs are quiet by default, and `LOG_LEVEL=debug mix ...` brings the debug logs back for one run without editing the config
- **Reading output of a run** — don't pipe `mix test` or `mix run` into `tail`, `head` or `grep`. Write the output to a new file outside the project, then read parts of it:

  ```sh
  LOG="${TMPDIR:-/tmp}/membrane-$(date +%m%d-%H%M%S).log"; mix test > "$LOG" 2>&1; echo "exit=$? log=$LOG"; tail -n 30 "$LOG"
  ```

  - The printed `exit` code and the tail say whether the run passed. A `grep` that finds nothing doesn't prove it
  - Query the printed path as often as you need instead of rerunning: `grep -nE -A8 '\*\* \(|\[error\]' <log>` for crashes and their stacktraces, `grep -n '<child name>' <log>` for one component (with `LOG_LEVEL=debug`)
  - Every run gets its own file, named after its start time. Always use the path printed by the latest run, and rerun after you change the code; older files are there to compare with (`diff`)
  - The log stays out of the repository, and unlike `mix run ... | head` a file can't kill the VM in the middle of a write and leave an `erl_crash.dump`

---

## Common Pitfalls

- **Modifying code in `deps/` directory** - never do that
- **Defining only some clauses of a callback** — your clauses replace the default implementation, so `handle_child_notification/4`, `handle_info/3` or `handle_parent_notification/3` crash with a `FunctionClauseError` on any other message (elements and bins from plugins do send notifications you don't expect); end them with a catch-all clause
- **`Pad.ref/2` without `require Membrane.Pad`** — `Pad.ref` is a macro; without the `require` (in tests too) compilation fails with `Pad.ref/2 is undefined or private`
- **Using `child/2` for an already-spawned child** — `child/2` always spawns a new process; use `get_child/1` to reference an existing one; duplicating a name raises an error
- **Linking static pads outside the spawning spec** — static pads must be linked in the same `spec` that spawns the component; a component spawned with an unlinked static pad raises a `Membrane.ParentError`
- **Producing data before `handle_playing/2`** — pads are not ready until `:playing`; `:buffer`, `:stream_format`, `:event`, `:end_of_stream`, `:demand` and `:redemand` actions returned earlier (from `handle_setup/2`, or from `handle_pad_added/3` and `handle_parent_notification/3` while `ctx.playback` is `:stopped`) raise a `Membrane.ActionError` (`Cannot invoke this action while component playback is stopped`)
- **Heavy work in `handle_init/2`** — `handle_init` is synchronous and blocks the parent; move file I/O, network connections, etc. to `handle_setup/2`
- **Returning non-spec actions from `handle_init/2`** — we recommend to return only `:spec` action from this callback.
- **Not wiring a dynamic bin pad in `handle_pad_added/3`** — a dynamic bin pad (input or output) must be connected to an internal child within 5 seconds or a `Membrane.LinkError` is raised
- **Unlinking a dynamic bin pad** — a bin keeps the inner link of a dynamic pad after the pad was unlinked from outside, so the obvious code breaks as soon as a pad is unlinked and used again. Follow [Bins Whose Dynamic Pads Get Unlinked](#bins-whose-dynamic-pads-get-unlinked) whenever children linked to a bin's dynamic pads can be removed while the bin lives
- **Reusing a child name or pad ref right after `remove_children`** — removal is asynchronous. The name stays taken until the child is gone from `ctx.children`, and a spec that reuses it earlier raises `Membrane.ParentError` (`Duplicated names in children specification`). `handle_child_terminated/3` is the first callback in which the child is gone, so a `spec` returned from it can already reuse the name and link the same pad ref again (in tests wait for `assert_child_terminated/2`)
- **Using `Membrane.FilterAggregator`** — never use it, it is deprecated; to group several children into one component write a `Membrane.Bin`

---

## How to Approach Tasks

- **New component** — before writing a new element, check [packages_list.md](https://membrane-core.hexdocs.pm/packages_list.md) to see if it already exists in an existing plugin; if not, identify subtype (Source/Filter/Sink/Endpoint/Bin), define pads, implement required callbacks (`handle_buffer/4` for filters/sinks, `handle_demand/5` for manual-flow sources)
- **Generating boilerplate** — use `mix membrane.gen.filter MyApp.MyFilter`, `mix membrane.gen.source`, `mix membrane.gen.sink`, `mix membrane.gen.endpoint`, `mix membrane.gen.bin`, `mix membrane.gen.pipeline` instead of writing component skeletons by hand
- **Choosing element subtype** — prefer `Filter` for transformations (has sensible defaults for stream_format forwarding); use `Endpoint` only when output is unrelated to input (e.g. a UDP Endpoint); use `Source`/`Sink` for pure producers/consumers
- **Flow control** — default to `:auto` on input pads and Filters' output pads; only use `:manual` when you need fine-grained backpressure control; output pads of Sources/Endpoints can't be `:auto` and need `:manual` (with `handle_demand/5`) or `:push`. Almost the only use case of `:push` are output pads of Sources/Endpoints that cannot control when they produce data, e.g. UDP Source/Endpoint.
- **Pipeline topology** — use the ChildrenSpec DSL (`child/2`, `get_child/1`, `via_in/2`, `via_out/2`) (more info: [Membrane.ChildrenSpec](https://membrane-core.hexdocs.pm/Membrane.ChildrenSpec.md))
- **Static vs dynamic topology** — return `spec:` from `handle_init/2` for static pipelines; return additional `spec:` actions from any callback (e.g. `handle_child_notification/4`) to grow the topology at runtime
- **Naming children** — use atoms (`:source`) for singletons, tuples (`{:decoder, track_id}`) for multi-instance children of the same type
- **Detecting pipeline completion** — implement `handle_element_end_of_stream/4` in the pipeline to know when a sink's input pad received EOS; then return `{[terminate: :normal], state}` (doesn't work if sink is a Membrane.Bin - then expect a custom message from the bin in `handle_child_notification` callback instead, if the bin sends it). An element's `handle_end_of_stream/3` returns before its parent gets `handle_element_end_of_stream/4`, so a sink can flush and close its output in that callback
- **Dynamic tracks** (demuxers, variable inputs) — use the Dynamic Pads Pattern below
- **Crash isolation** — group children with `{spec, group: <name>, crash_group_mode: :temporary}`; handle recovery in `handle_crash_group_down/3`; see [Crash Groups guide](https://membrane-core.hexdocs.pm/crash_groups.md)
- **Callback context** — every callback receives `ctx`; Pipelines and Bins have `ctx.children`, Elements and Bins have `ctx.pads`, all of them have `ctx.playback`; `handle_crash_group_down/3` also has `ctx.members`, `ctx.crash_initiator` and `ctx.crash_reason`; `handle_child_terminated/3` also has `ctx.exit_reason`, `ctx.group_name` and `ctx.crash_initiator`; see [Pipeline.CallbackContext](https://membrane-core.hexdocs.pm/Membrane.Pipeline.CallbackContext.md), [Bin.CallbackContext](https://membrane-core.hexdocs.pm/Membrane.Bin.CallbackContext.md), [Element.CallbackContext](https://membrane-core.hexdocs.pm/Membrane.Element.CallbackContext.md)
- **Logging** — utilize `Membrane.Logger` instead of `Logger` in Membrane components; it prepends component path and name to log messages. Requires `require Membrane.Logger` in the module before calling any logging functions.
- **Inserting debug probes** — add `child(:probe, %Membrane.Debug.Filter{handle_buffer: &IO.inspect(&1, label: :buffer)})` between any two elements to log buffers without changing pipeline logic. You can use different logging functions than `IO.inspect/2`. More info: [Membrane.Debug.Filter](https://membrane-core.hexdocs.pm/Membrane.Debug.Filter.md).
- **Debugging** — check pad `accepted_format` compatibility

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

**Stream format and EOS rules (critical for filter authors):**
- A source/filter **must send `{:stream_format, {pad, format}}` before the first buffer** on each output pad, or it crashes with a `Membrane.ElementError`
- The default [`handle_stream_format/4`](https://membrane-core.hexdocs.pm/Membrane.Element.WithInputPads.md) in filters forwards the format downstream — if you override it, you must forward manually or return the `{:stream_format, ...}` action yourself
- The default [`handle_end_of_stream/3`](https://membrane-core.hexdocs.pm/Membrane.Element.WithInputPads.md) in filters forwards EOS downstream — overriding without forwarding will stall the pipeline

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
- If the children linked to a bin's dynamic pads can be removed while the bin lives, wire the pads as in [Bins Whose Dynamic Pads Get Unlinked](#bins-whose-dynamic-pads-get-unlinked)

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

## Bins Whose Dynamic Pads Get Unlinked

When the peer of a bin's dynamic pad (input or output) is removed, the bin gets `handle_pad_removed/3`, but it keeps the inner link it made for that pad in `handle_pad_added/3`. What fails because of that:

- Linking the same pad ref of the bin again → the bin crashes with `Membrane.LinkError` (`Attempted to link the following pads more than once: ... of child {Membrane.Bin, :itself}`)
- Returning `remove_link` for the inner link from the bin's `handle_pad_removed/3` → the bin crashes with `Membrane.UnknownPadError`
- Giving each bin pad its own inner child and returning `remove_children` from `handle_pad_removed/3` → works only if the pad ref comes back late; if it comes back at once, the old child's death removes the new pad and the parent crashes with `Membrane.CallbackError` (`handle_child_pad_removed/4 is not implemented`)

**In the parent** — never link a pad ref of a bin a second time. Use a new id for every link, e.g. `via_out(Pad.ref(:output, make_ref()))`. This is enough when you write both the bin and its parent and links change rarely (every unlink leaves one stale entry in the bin).

**In the bin** — when its users may reuse pad refs, or links come and go often, remove the stale inner link in a later callback and let a pad that comes back too early wait for it:

```elixir
# state has: stale: MapSet.new(), waiting: MapSet.new()

def handle_pad_added(pad, _ctx, state) do
  if pad in state.stale,
    do: {[], %{state | waiting: MapSet.put(state.waiting, pad)}},
    else: {[spec: link(pad)], state}
end

def handle_pad_removed(pad, _ctx, state) do
  send(self(), {:remove_stale_link, pad})
  {[], %{state | stale: MapSet.put(state.stale, pad)}}
end

def handle_info({:remove_stale_link, pad}, _ctx, state) do
  relink = if pad in state.waiting, do: [spec: link(pad)], else: []
  state = %{state | stale: MapSet.delete(state.stale, pad), waiting: MapSet.delete(state.waiting, pad)}
  # {child, pad ref of that child}; here the inner child's pad has the same ref as the bin's pad
  {[remove_link: {:core, pad}] ++ relink, state}
end

def handle_info(_message, _ctx, state), do: {[], state}

defp link(pad), do: get_child(:core) |> via_out(pad) |> bin_output(pad)
# for a dynamic input pad: bin_input(pad) |> via_in(pad) |> get_child(:core)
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
- `%Testing.Sink{autodemand: false}` consumes only on request: `Testing.Pipeline.notify_child(pipeline, :sink, {:make_demand, n})`. Call `assert_sink_playing(pipeline, :sink)` first, a demand made earlier crashes the sink. A sink that never demands is the way to test backpressure
- `Testing.Pipeline.execute_actions(pipeline, spec: ...)` (or `remove_children: ...`) changes the topology of a running test pipeline
- `assert_child_playing/2`, `assert_child_terminated/2`, `assert_child_pad_removed/3` wait for lifecycle changes; use them instead of `Process.sleep/1`

---

## Built-in Utility Elements

| Module | Purpose |
|--------|---------|
| `Membrane.Funnel` | Multiple inputs → one output |
| `Membrane.Tee` | One input → multiple outputs. Its input must be linked before any of its output pads, otherwise it crashes with `KeyError :input`: in a spec, write the link into the tee before the links out of it; in a bin, don't link the tee straight to `bin_input()`, put a pass-through element in between (`bin_input() \|> child(:in, Membrane.Debug.Filter) \|> child(:tee, Membrane.Tee)`) |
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
