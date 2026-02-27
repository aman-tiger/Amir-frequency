
with open('d:/flutter_projects/musicapp/source_base/ios/Classes/SoundGeneratorPlugin.swift', 'r') as f:
    lines = f.readlines()

level = 0
for i, line in enumerate(lines):
    delta = line.count('{') - line.count('}')
    old_level = level
    level += delta
    print(f"{i + 1:3}: {old_level} -> {level} | {line.strip()[:40]}")
