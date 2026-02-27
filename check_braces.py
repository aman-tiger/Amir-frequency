
with open('d:/flutter_projects/musicapp/source_base/ios/Classes/SoundGeneratorPlugin.swift', 'r') as f:
    lines = f.readlines()

stack = []
for i, line in enumerate(lines):
    for j, char in enumerate(line):
        if char == '{':
            stack.append((i + 1, j + 1))
        elif char == '}':
            if not stack:
                print(f"Extraneous '}}' at line {i + 1}, col {j + 1}")
            else:
                stack.pop()

if stack:
    for item in stack:
        print(f"Unclosed '{{' at line {item[0]}, col {item[1]}")
else:
    print("Perfectly balanced.")
