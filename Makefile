-include .env

.PHONY: all test deploy

build :; forge build

test :; forge test

install :; forge install OpenZeppelin/openzeppelin-contracts 

deploy-sepolia :; @forge script script/DeployBorisToken.s.sol:DeployBorisToken --rpc-url $(SEPOLIA_RPC_URL) --account myaccount --broadcast --verify --etherscan-api-key $(ETHERSCAN_API_KEY) -vvvv

deploy-vester-sepolia :; @forge script script/DeployBorisVester.s.sol:DeployBorisVester --rpc-url $(SEPOLIA_RPC_URL) --account myaccount --broadcast --verify --etherscan-api-key $(ETHERSCAN_API_KEY) -vvvv

deploy-protocol-sepolia :; @forge script script/DeployProtocol.s.sol:DeployProtocol --rpc-url $(SEPOLIA_RPC_URL) --account myaccount --broadcast --verify --etherscan-api-key $(ETHERSCAN_API_KEY) -vvvv

snapshot :; forge snapshot