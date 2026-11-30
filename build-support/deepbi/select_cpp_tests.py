import hashlib
import json
import sys
from pathlib import Path


def select_tests(names, shard, count):
    if not 1 <= shard <= count:
        raise ValueError(f'Invalid C++ shard {shard}/{count}')

    def name_hash(index):
        return hashlib.sha256(names[index].encode('utf-8')).digest()

    ordered = sorted(range(len(names)), key=name_hash)
    selected = ordered[shard - 1::count]
    # CTest would run every binary for an empty index selection
    if not selected:
        raise ValueError(f'No C++ tests in shard {shard}/{count} ({len(names)} registered)')
    return sorted(index + 1 for index in selected)


if __name__ == '__main__':
    inventory, shard, count = sys.argv[1:]
    names = [test['name'] for test in json.loads(Path(inventory).read_text())['tests']]
    indices = select_tests(names, int(shard), int(count))
    # CTest -I takes start,end,stride followed by explicit one-based indices
    print('0,0,0', *indices, sep=',')
