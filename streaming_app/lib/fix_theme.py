import os
import re

lib_dir = r"d:\client-project-Flutter\client-project\streaming_app\lib"
import_stmt = "import 'package:palm_tv/core/constants/theme_extension.dart';\n"

replacements = {
    'AppColors.primaryBg': 'context.primaryBg',
    'AppColors.secondaryBg': 'context.secondaryBg',
    'AppColors.tertiaryBg': 'context.tertiaryBg',
    'AppColors.textPrimary': 'context.textPrimary',
    'AppColors.textSecondary': 'context.textSecondary',
    'AppColors.textTertiary': 'context.textTertiary',
    'AppColors.borderDark': 'context.borderDark',
    'AppColors.dividerColor': 'context.dividerColor',
    'AppColors.overlayDark': 'context.overlayDark',
    'AppColors.overlayLight': 'context.overlayLight',
}

def remove_const(text):
    # Regex to remove `const ` in front of widgets/styles that now have context.*
    # e.g., const Text('...', style: const TextStyle(color: context.textPrimary))
    # We will do a generic replacement: if a line contains `context.`, remove `const ` from it if it's applying to a widget
    # Actually, a simpler way is: if `context.` is in the line, and `const ` is in the line, we might need to remove `const `.
    # But wait! A line might have `const SizedBox()` AND `Text(..., color: context.textPrimary)`. Removing all `const ` breaks nothing functionally, just loses a micro-optimization.
    
    # Let's target specific patterns we saw in grep
    patterns_to_deconst = [
        r'const\s+(TextStyle\(.*?context\.[a-zA-Z]+.*?\))',
        r'const\s+(Icon\(.*?context\.[a-zA-Z]+.*?\))',
        r'const\s+(Center\(.*?context\.[a-zA-Z]+.*?\))',
        r'const\s+(BorderSide\(.*?context\.[a-zA-Z]+.*?\))',
        r'const\s+(Text\(.*?context\.[a-zA-Z]+.*?\))',
        r'const\s+(Padding\(.*?context\.[a-zA-Z]+.*?\))'
    ]
    for _ in range(3): # repeat to catch nested like const Center(child: const CircularProgressIndicator(...))
        for p in patterns_to_deconst:
            text = re.sub(p, r'\1', text)
            
    # Also if a whole line has `const ` at the start but uses `context.`, remove the `const `
    # E.g. `const Text('No results found', style: TextStyle(color: context.textSecondary)),`
    lines = text.split('\n')
    for i, line in enumerate(lines):
        if 'context.' in line and 'const ' in line:
            # specifically if `const Text` or `const Center` etc
            lines[i] = re.sub(r'const\s+(Text|Center|Icon|TextStyle|BorderSide|Padding|SizedBox|Row|Column|Container|CircularProgressIndicator)', r'\1', lines[i])
    return '\n'.join(lines)


def process_file(filepath):
    if "video_details_screen.dart" in filepath or "app_colors.dart" in filepath or "theme_extension.dart" in filepath:
        return

    with open(filepath, 'r', encoding='utf-8') as f:
        content = f.read()

    original_content = content

    for old, new in replacements.items():
        content = content.replace(old, new)

    if content != original_content:
        content = remove_const(content)
        
        # Add import
        if "theme_extension.dart" not in content:
            # find first import
            lines = content.split('\n')
            for i, line in enumerate(lines):
                if line.startswith('import '):
                    lines.insert(i, import_stmt.strip())
                    break
            content = '\n'.join(lines)
            
        with open(filepath, 'w', encoding='utf-8') as f:
            f.write(content)
        print(f"Updated {filepath}")

for root, dirs, files in os.walk(lib_dir):
    for file in files:
        if file.endswith('.dart'):
            process_file(os.path.join(root, file))

print("Done")
