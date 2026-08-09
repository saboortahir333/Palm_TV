import os
import re

lib_dir = r"d:\client-project-Flutter\client-project\streaming_app\lib\features"

def remove_widget_consts(filepath):
    if "video_details_screen.dart" in filepath:
        return

    with open(filepath, 'r', encoding='utf-8') as f:
        content = f.read()

    # We want to remove `const ` when it is followed by a Capital letter (like a widget)
    # or followed by `[` (like a list).
    # Regex: `\bconst\s+([A-Z]|\[)` -> `\1`
    # Also handle things like `const <Widget>[`
    
    # We'll just do a global replace of `const ` -> `` for any `const ` that isn't `const Type `
    # E.g. `const Center(` -> `Center(`
    # `const [` -> `[`
    
    original = content
    # Replace `const ` before anything that looks like a constructor or list
    # e.g. const Text, const Icon, const SizedBox, const EdgeInsets, const BoxDecoration, const LinearGradient
    # Let's just remove `const ` globally except for variable declarations.
    # Actually, a regex that removes `const ` before any word starting with uppercase or `[`
    content = re.sub(r'\bconst\s+([A-Z]\w*|\[|<)', r'\1', content)
    
    if content != original:
        with open(filepath, 'w', encoding='utf-8') as f:
            f.write(content)
        print(f"Stripped const from {filepath}")

for root, dirs, files in os.walk(lib_dir):
    for file in files:
        if file.endswith('.dart'):
            remove_widget_consts(os.path.join(root, file))

print("Done stripping consts.")
