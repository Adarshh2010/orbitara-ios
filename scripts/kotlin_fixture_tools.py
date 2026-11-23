"""Temporary JVM compilation for native differential tests; no Android app/SDK or downloads."""
import pathlib
import re
import subprocess
import tempfile


def source_block(source, marker):
    start = source.index(marker)
    opening = source.index('{', start)
    depth = 1
    for pos in range(opening + 1, len(source)):
        depth += (source[pos] == '{') - (source[pos] == '}')
        if depth == 0:
            return source[start:pos + 1]
    raise ValueError(f'Unclosed Kotlin source block: {marker}')


def compile_and_run(sources, main_class, input_text):
    cache = pathlib.Path.home() / '.gradle/caches/modules-2/files-2.1'
    def artifact(group, name):
        files = list((cache / group / name).glob('*/*/*.jar'))
        if not files:
            raise RuntimeError(f'Missing cached Kotlin compiler dependency: {name}')
        return max(files, key=lambda f: tuple(int(n) for n in re.findall(r'\d+', f.parents[1].name)))
    libs = [artifact('org.jetbrains.kotlin', n) for n in ['kotlin-compiler-embeddable', 'kotlin-stdlib', 'kotlin-script-runtime', 'kotlin-reflect', 'kotlin-daemon-embeddable']]
    libs += [artifact('org.jetbrains.kotlinx', 'kotlinx-coroutines-core-jvm'), artifact('org.jetbrains', 'annotations')]
    java = pathlib.Path('/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home/bin/java')
    if not java.exists():
        java = pathlib.Path('/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/java')
    if not java.exists():
        raise RuntimeError('A local JDK is required for the Kotlin fixture harness')
    with tempfile.TemporaryDirectory(prefix='orbitara-kotlin-fixtures-') as directory:
        root = pathlib.Path(directory)
        paths = []
        for name, text in sources.items():
            path = root / name
            path.write_text(text); paths.append(str(path))
        inputs = root / 'inputs.tsv'; inputs.write_text(input_text)
        cp = ':'.join(map(str, libs))
        result = subprocess.run([str(java), '-cp', cp, 'org.jetbrains.kotlin.cli.jvm.K2JVMCompiler', '-no-stdlib', '-no-reflect',
                                 '-classpath', cp, '-d', str(root / 'classes'), *paths])
        if result.returncode:
            raise RuntimeError('Kotlin fixture compilation failed; see the compiler diagnostics above')
        return subprocess.check_output([str(java), '-cp', str(root / 'classes') + ':' + cp, main_class, str(inputs)], text=True)
