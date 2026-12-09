.PHONY: help build test unit fuzz fmt check clean anvil deploy deploy-local

help:
	@echo "Available targets:"
	@echo "  make build        Build all contracts"
	@echo "  make test         Run the complete Foundry test suite"
	@echo "  make unit         Run unit tests"
	@echo "  make fuzz         Run invariant and fuzz tests"
	@echo "  make fmt          Format Solidity source and tests"
	@echo "  make check        Format-check and test the project"
	@echo "  make clean        Remove Foundry build artifacts"
	@echo "  make anvil        Start a local Anvil node"
	@echo "  make deploy-local Deploy DSC to Anvil"
	@echo "  make deploy       Deploy DSC using a configured RPC URL"

build:
	forge build

test:
	forge test

unit:
	forge test --match-path "test/unit/*.sol"

fuzz:
	forge test --match-path "test/fuzz/*.sol"

fmt:
	forge fmt

check:
	forge fmt --check
	forge test

clean:
	forge clean

anvil:
	anvil

deploy-local:
	forge script script/DeployDSC.s.sol --rpc-url http://127.0.0.1:8545 --broadcast

deploy:
	@test -n "$(RPC_URL)" || (echo "RPC_URL is required (for example: make deploy RPC_URL=\$${SEPOLIA_RPC_URL})" && exit 1)
	forge script script/DeployDSC.s.sol --rpc-url "$(RPC_URL)" --broadcast
