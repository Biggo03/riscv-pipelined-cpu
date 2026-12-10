"""Resolve uniquely named SystemVerilog sources within an RTL tree."""

from pathlib import Path
import re


class RtlSources:
    def __init__(self, rtl_dir):
        self.root = Path(rtl_dir).resolve()
        self.by_name = {}
        for path in sorted(self.root.rglob("*.sv")):
            relative = path.relative_to(self.root)
            if any(part.startswith(".") for part in relative.parts):
                continue
            resolved = path.resolve()
            if not resolved.is_relative_to(self.root):
                continue
            if path.stem in self.by_name:
                raise ValueError(
                    f"Ambiguous RTL filename {path.name}: "
                    f"{self.by_name[path.stem]} and {resolved}"
                )
            self.by_name[path.stem] = resolved

    def find(self, module_name):
        return self.by_name.get(module_name)

    def require(self, filename):
        """Accept a unique basename or an explicit path relative to the RTL root."""
        relative = Path(filename)
        if relative.parent != Path("."):
            path = (self.root / relative).resolve()
            if path.is_relative_to(self.root) and path in self.by_name.values():
                return path
        else:
            path = self.find(relative.stem)
            if path is not None:
                return path
        raise FileNotFoundError(f"RTL source {filename!r} not found under {self.root}")


def instantiated_modules(source):
    """Find u_-prefixed instances, including multiline parameter overrides.

    This follows the repository's module-name/filename and instance conventions;
    it is not a SystemVerilog parser or preprocessor.
    """
    source = re.sub(r"//[^\n]*|/\*.*?\*/", " ", source, flags=re.DOTALL)
    pattern = re.compile(
        r"^\s*([A-Za-z_]\w*)\s+(?:#\s*\(|(u_\w+)\s*\()", re.MULTILINE
    )
    for match in pattern.finditer(source):
        if match.group(2):
            yield match.group(1)
            continue
        # Skip balanced parameter parentheses before looking for the instance.
        depth = 1
        position = match.end()
        while position < len(source) and depth:
            if source[position] == "(":
                depth += 1
            elif source[position] == ")":
                depth -= 1
            position += 1
        if depth == 0 and re.match(r"\s*u_\w+\s*\(", source[position:]):
            yield match.group(1)


def dependency_paths(rtl_dir, module_path, module_paths=None):
    """Return dependencies in first-use order, traversing each source once."""
    sources = RtlSources(rtl_dir)
    paths = list(dict.fromkeys(Path(p).resolve() for p in (module_paths or [])))
    included = set(paths) | {Path(module_path).resolve()}
    visited = set()

    def visit(path):
        path = Path(path).resolve()
        if path in visited:
            return
        visited.add(path)
        for module in instantiated_modules(path.read_text()):
            dependency = sources.find(module)
            # Testbench/library modules remain handled by compiler libraries.
            if dependency is None:
                continue
            if dependency not in included:
                included.add(dependency)
                paths.append(dependency)
            visit(dependency)

    visit(module_path)
    return paths
