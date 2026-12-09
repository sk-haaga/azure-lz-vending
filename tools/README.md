# Vending tools

| Tool | What it does |
| --- | --- |
| `validate.py` | Checks every request: schema, naming, type rules, IP plan, review labels |
| `ipam.py` | Allocates spoke ranges from `ipam/allocations.yaml` and checks the plan for overlaps |
| `schema/request.schema.json` | JSON Schema of a request (draft 2020-12) |

```bash
pip install -r tools/requirements.txt
python -m pytest -q tools/tests       # unit tests
python tools/ipam.py allocate         # give new requests a range
python tools/ipam.py check            # whole IP plan consistent?
python tools/validate.py              # all requests valid?
```

The pipelines run the same commands, so a request that passes here passes there.
