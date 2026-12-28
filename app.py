import json
from pathlib import Path


def inspect(folder):
    root = Path(folder)
    if not root.is_dir():
        raise ValueError("프로젝트 폴더를 선택하세요.")
    return [p for p in ("package.json", "requirements.txt", "pyproject.toml", "Cargo.toml", "go.mod", "Dockerfile") if (root / p).is_file()]


if __name__ == "__main__":
    import argparse
    cli = argparse.ArgumentParser()
    cli.add_argument("path")
    print(json.dumps(inspect(cli.parse_args().path), ensure_ascii=False, indent=2))
