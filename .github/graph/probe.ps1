$ErrorActionPreference = 'Stop'
function Add-Probe($file, $anchor, $extra, $after = '') {
    $path = (Resolve-Path $file).Path
    $source = [IO.File]::ReadAllText($path)
    $start = $source.IndexOf($after)
    if ($start -lt 0) { throw "Missing $after" }
    $at = $source.IndexOf($anchor, $start)
    if ($at -lt 0) { throw "Missing $anchor" }
    [IO.File]::WriteAllText($path, $source.Insert($at + $anchor.Length, "`n$extra"))
}
Add-Probe crates/nsh-core/src/reactive.rs 'impl<H: Host> Graph<H> {' @'
    pub(crate) fn bench_bytes(&self) -> usize {
        let arena = self.nodes.capacity() * std::mem::size_of::<Node<H>>()
            + self.free.capacity() * std::mem::size_of::<u32>();
        arena + self.nodes.iter().map(|n| {
            (n.sources.capacity() + n.observers.capacity()) * std::mem::size_of::<(u32, u32)>()
                + n.owned.capacity() * std::mem::size_of::<SlotRef>()
                + n.cleanups.capacity() * std::mem::size_of::<H::Cleanup>()
        }).sum::<usize>()
    }
'@
Add-Probe crates/nsh-core/src/element/reactive.rs 'impl Runtime {' @'
    pub(crate) fn bench_sample(&self, phase: &str) {
        use std::io::Write;
        let Some(path) = std::env::var_os("GRAPH_LOG") else { return };
        let _entered = self.enter();
        let graph = graph();
        let (live, slots) = graph.slots();
        let bytes = graph.bench_bytes();
        let mut f = std::fs::OpenOptions::new().create(true).append(true).open(path).unwrap();
        writeln!(f, "{phase},{live},{slots},{bytes}").unwrap();
    }
'@
Add-Probe crates/nsh-core/src/core/components.rs 'impl<M: TextEngine> Core<M> {' @'
    pub fn bench_sample(&self, phase: &str) {
        self.components.runtime.bench_sample(phase);
    }
'@
$engine = 'crates/nsh-engine/src/lib.rs'
Add-Probe $engine 'self.state.run_on_main_thread(&*self.sink);' '        self.state.core.bench_sample("gc");' 'self.state.nodes_changed_since_gc = false;'
if (Select-String -Path $engine -Pattern '__compact_component_graph' -Quiet) {
    Add-Probe $engine 'self.state.core.__compact_component_graph();' '            self.state.core.bench_sample("compact");'
}
