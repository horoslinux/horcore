"""Print requirements needed to build and install Limon offline."""
import sys
import tomllib


def requirements(data):
    project = data.get("project", {})
    dynamic = set(project.get("dynamic", []))
    if dynamic.intersection({"dependencies", "optional-dependencies"}):
        raise ValueError("Limon dependencies must be declared in pyproject.toml")
    groups = project.get("optional-dependencies", {})
    result = ["setuptools", "wheel"]
    result.extend(data.get("build-system", {}).get("requires", ["setuptools>=40.8"]))
    result.extend(project.get("dependencies", []))
    for group in ("all", "claude", "openai", "gemini"):
        result.extend(groups.get(group, []))
    return list(dict.fromkeys(result))


if __name__ == "__main__":
    with open(sys.argv[1], "rb") as source:
        for requirement in requirements(tomllib.load(source)):
            print(requirement)
