.PHONY: data test demo validate map

data:
	python3 data/generate.py

test:
	cd mcp && uv run pytest
	cd buyer-connector && npm test
	cd demo && npm test

demo:
	cd mcp && uv run view-buyer

validate:
	python3 scripts/validate_metadata.py
	cd mcp && uv run python ../scripts/data360/ingest.py
	python3 scripts/cpq/apply_slice.py
	python3 scripts/revenue/apply_slice.py
	python3 scripts/load/map_and_load.py map --org cpq --out build/mapped/cpq
	python3 scripts/load/map_and_load.py map --org revenue --out build/mapped/revenue
	python3 scripts/load/map_and_load.py map --org agentforce --out build/mapped/agentforce

map: validate
