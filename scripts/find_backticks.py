content = open('server/cloudflare-worker/worker.js', encoding='utf-8').read()
lines = content.split('\n')

BT = chr(96)  # backtick character

# Find renderAdminHTML start (0-indexed)
start_line = None
for i, l in enumerate(lines):
    if 'function renderAdminHTML' in l:
        start_line = i
        break

if start_line is None:
    print("renderAdminHTML not found!")
    exit(1)

print(f"renderAdminHTML starts at line {start_line + 1}")

found = []
for i in range(start_line, min(start_line + 1600, len(lines))):
    l = lines[i]
    if BT in l:
        stripped = l.strip()
        # Skip the opening template literal line (return `...)
        if i == start_line + 1 and stripped.startswith('return'):
            continue
        found.append(f"Line {i+1}: {stripped[:130]}")

print(f"\nFound {len(found)} backtick occurrences in HTML region:")
for f in found:
    print(f)

