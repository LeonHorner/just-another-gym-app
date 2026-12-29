import json, sys
d = json.load(open(sys.argv[1]))
for name, action in d["actions"].items():
    print("ACTION", name, json.dumps({k: v for k, v in action.items() if k not in ("parameters", "title", "descriptionMetadata")}))
