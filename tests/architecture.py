"""Check the package graph and exercise each layer with only its allowed dependencies."""
from pathlib import Path
import re
import shutil
import tempfile

from k_runner import run_program

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "src"
DEPENDS = {
    "domain": (),
    "application": ("domain",),
    "presentation": ("application",),
    "infrastructure": ("application",),
}
OUTER = {"presentation", "infrastructure"}


def check_imports(path, allowed):
    source = re.sub(r"//[^\n]*", "", path.read_text(encoding="utf-8"))
    imports = re.findall(r"\bimport\s+([^;]+);", source)
    if sorted(imports) != sorted(allowed):
        raise ValueError(f"{path}: expected {sorted(allowed)}, found {imports}")
    if re.sub(r"namespace\s+ktui\s*;|\bimport\s+[^;]+;", "", source).strip():
        raise ValueError(f"{path}: layer entries can only compose modules")


def closure(name):
    result = {name}
    for dependency in DEPENDS[name]:
        result.update(closure(dependency))
    return result


def check_references(sources):
    # K specializes generics on demand. Check direct calls and type
    # annotations even in functions not instantiated by an isolated probe.
    owners = {}
    for layer,path,code in sources:
        for symbol in re.findall(r"^(?:root |extern )?(?:fn|enum|struct|let|var) (\w+)",code,re.M):
            owners.setdefault(symbol,set()).add(layer)
    for layer,path,code in sources:
        allowed = closure(layer)
        calls = re.findall(r"(?<![.\w])(\w+)\s*\(",code)
        types = re.findall(r"(?:->|:)\s*(?:const\s+)?([A-Z]\w*)",code)
        for name in set(calls+types):
            if name in owners and owners[name].isdisjoint(allowed):
                raise ValueError(f"{path}: {name} belongs to {sorted(owners[name])}")


def check_graph():
    if set(ROOT.glob("*.k")) != {ROOT/"ktui.k"}:
        raise ValueError("place new implementation modules in a layer under src")
    check_imports(ROOT/"ktui.k", {"src."+name for name in OUTER})
    covered = set()
    sources = []
    for layer,requires in DEPENDS.items():
        entry = SRC/(layer+".k")
        members = sorted((SRC/layer).glob("*.k"))
        imports = ["src."+name for name in requires] or ["std"]
        check_imports(entry, imports+["src."+layer+"."+p.stem for p in members])
        covered.update([entry,*members])
        for path in members:
            code = re.sub(r'//[^\n]*|"(?:[^"\\]|\\.)*"', '', path.read_text(encoding="utf-8"))
            sources.append((layer,path,code))
            if re.search(r"\bimport\b(?!\s+math\s*;)",code):
                raise ValueError(f"{path}: declare package dependencies in the layer entry")
            if layer != "infrastructure" and re.search(r"\b(?:extern|native_\w+)\b",code):
                raise ValueError(f"{path}: native access outside infrastructure")
            if layer == "domain" and re.search(r"^var\s",code,re.M):
                raise ValueError(f"{path}: shared mutable state in domain")
    outside = set(SRC.rglob("*.k"))-covered
    if outside:
        raise ValueError(f"unassigned modules: {outside}")
    check_references(sources)


def isolated(layer, engine="run"):
    with tempfile.TemporaryDirectory(prefix="ktui-layer-") as tmp:
        package = Path(tmp)/"ktui"
        tests = package/"tests"
        tests.mkdir(parents=True)
        (package/"src").mkdir()
        (package/"ktui.k").write_text(f"namespace ktui;\nimport src.{layer};\n")
        for name in sorted(closure(layer)):
            shutil.copy(SRC/(name+".k"),package/"src")
            shutil.copytree(SRC/name,package/"src"/name)
        if layer == "infrastructure":
            shutil.copy(ROOT/"ktui.build",package)
        else:
            (package/"ktui.build").write_text('exclude = ["tests"];\nmain_thread_only = true;\n')
        probe = "layer_"+layer+".k"
        shutil.copy(ROOT/"tests"/probe,tests)
        run_program(probe, tests, tmp, engine, ["--debug"], [])
        print(f"{layer} isolated build and behavior passed",flush=True)


if __name__ == "__main__":
    check_graph()
    for layer in DEPENDS:
        isolated(layer)
