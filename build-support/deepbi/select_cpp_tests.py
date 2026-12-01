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
    return sorted(index + 1 for index in selected)


def write_ctest_selection(inventory, shard, count, split_test, output):
    names = [test['name'] for test in json.loads(Path(inventory).read_text())['tests']]
    indices = select_tests(names, shard, count)
    split = count > 1 and split_test in names
    if not indices and not split:
        raise ValueError(f'No C++ tests in shard {shard}/{count} ({len(names)} registered)')
    if split:
        indices = [i for i in indices if names[i - 1] != split_test]
    # An empty file tells the caller to skip the ordinary CTest invocation
    with Path(output).open('w') as stream:
        if indices:
            print('0,0,0', *indices, sep=',', file=stream)
    if split:
        print(split_test)


def select_gtest_cases(listing, binary, shard, count):
    prefix = f'test descriptor: {binary}:::'
    cases = [line[len(prefix):] for line in Path(listing).read_text().splitlines()
             if line.startswith(prefix)]
    if not cases or len(cases) != len(set(cases)):
        raise ValueError(f'Empty or duplicate GoogleTest case inventory for {binary}')
    for i in select_tests(cases, shard, count):
        print(cases[i - 1])


if __name__ == '__main__':
    mode, inventory, shard, count, *args = sys.argv[1:]
    if mode == 'ctest':
        write_ctest_selection(inventory, int(shard), int(count), *args)
    elif mode == 'gtest':
        binary, = args
        select_gtest_cases(inventory, binary, int(shard), int(count))
    else:
        sys.exit(f'Unknown test inventory: {mode}')
