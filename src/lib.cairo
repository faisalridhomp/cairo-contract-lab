//! cairo-contract-lab — a small Starknet vault *accounting* lab.
//!
//! What this is: an owner-controlled, pausable ledger that tracks a `u256`
//! balance per `ContractAddress` (`deposit` / `withdraw` only move numbers
//! in storage and emit events).
//!
//! What this is NOT: it does not custody any ERC-20 / STRK / ETH. There is
//! no token transfer in or out, so a "balance" here is not backed by assets
//! held by the contract. Do not deploy this as a real vault.

use starknet::ContractAddress;

#[starknet::interface]
pub trait IVault<TContractState> {
    fn owner(self: @TContractState) -> ContractAddress;
    fn is_paused(self: @TContractState) -> bool;
    fn total_deposits(self: @TContractState) -> u256;
    fn balance_of(self: @TContractState, account: ContractAddress) -> u256;
    fn deposit(ref self: TContractState, amount: u256);
    fn withdraw(ref self: TContractState, amount: u256);
    fn pause(ref self: TContractState);
    fn unpause(ref self: TContractState);
    fn transfer_ownership(ref self: TContractState, new_owner: ContractAddress);
}

#[starknet::contract]
pub mod Vault {
    use core::num::traits::Zero;
    use starknet::storage::{
        Map, StorageMapReadAccess, StorageMapWriteAccess, StoragePointerReadAccess,
        StoragePointerWriteAccess,
    };
    use starknet::{ContractAddress, get_caller_address};

    #[storage]
    struct Storage {
        owner: ContractAddress,
        paused: bool,
        total_deposits: u256,
        balances: Map<ContractAddress, u256>,
    }

    #[event]
    #[derive(Drop, starknet::Event)]
    pub enum Event {
        Deposited: Deposited,
        Withdrawn: Withdrawn,
        Paused: Paused,
        Unpaused: Unpaused,
        OwnershipTransferred: OwnershipTransferred,
    }

    #[derive(Drop, starknet::Event)]
    pub struct Deposited {
        #[key]
        pub account: ContractAddress,
        pub amount: u256,
        pub new_balance: u256,
    }

    #[derive(Drop, starknet::Event)]
    pub struct Withdrawn {
        #[key]
        pub account: ContractAddress,
        pub amount: u256,
        pub new_balance: u256,
    }

    #[derive(Drop, starknet::Event)]
    pub struct Paused {
        #[key]
        pub by: ContractAddress,
    }

    #[derive(Drop, starknet::Event)]
    pub struct Unpaused {
        #[key]
        pub by: ContractAddress,
    }

    #[derive(Drop, starknet::Event)]
    pub struct OwnershipTransferred {
        #[key]
        pub previous_owner: ContractAddress,
        #[key]
        pub new_owner: ContractAddress,
    }

    #[constructor]
    pub fn constructor(ref self: ContractState, owner: ContractAddress) {
        assert(!owner.is_zero(), 'owner is zero');
        self.owner.write(owner);
        self.paused.write(false);
        self.total_deposits.write(0);
    }

    #[abi(embed_v0)]
    impl VaultImpl of super::IVault<ContractState> {
        fn owner(self: @ContractState) -> ContractAddress {
            self.owner.read()
        }

        fn is_paused(self: @ContractState) -> bool {
            self.paused.read()
        }

        fn total_deposits(self: @ContractState) -> u256 {
            self.total_deposits.read()
        }

        fn balance_of(self: @ContractState, account: ContractAddress) -> u256 {
            self.balances.read(account)
        }

        fn deposit(ref self: ContractState, amount: u256) {
            self.assert_not_paused();
            assert(amount > 0, 'amount is zero');
            let caller = get_caller_address();
            assert(!caller.is_zero(), 'caller is zero');

            // u256 addition panics on overflow in Cairo, so a deposit can
            // never silently wrap a balance or the total.
            let new_balance = self.balances.read(caller) + amount;
            self.balances.write(caller, new_balance);
            self.total_deposits.write(self.total_deposits.read() + amount);
            self.emit(Event::Deposited(Deposited { account: caller, amount, new_balance }));
        }

        fn withdraw(ref self: ContractState, amount: u256) {
            self.assert_not_paused();
            assert(amount > 0, 'amount is zero');
            let caller = get_caller_address();
            assert(!caller.is_zero(), 'caller is zero');

            let balance = self.balances.read(caller);
            assert(balance >= amount, 'insufficient balance');

            let new_balance = balance - amount;
            self.balances.write(caller, new_balance);
            self.total_deposits.write(self.total_deposits.read() - amount);
            self.emit(Event::Withdrawn(Withdrawn { account: caller, amount, new_balance }));
        }

        fn pause(ref self: ContractState) {
            self.assert_only_owner();
            assert(!self.paused.read(), 'already paused');
            self.paused.write(true);
            self.emit(Event::Paused(Paused { by: get_caller_address() }));
        }

        fn unpause(ref self: ContractState) {
            self.assert_only_owner();
            assert(self.paused.read(), 'not paused');
            self.paused.write(false);
            self.emit(Event::Unpaused(Unpaused { by: get_caller_address() }));
        }

        fn transfer_ownership(ref self: ContractState, new_owner: ContractAddress) {
            self.assert_only_owner();
            assert(!new_owner.is_zero(), 'new owner is zero');
            let previous_owner = self.owner.read();
            self.owner.write(new_owner);
            self
                .emit(
                    Event::OwnershipTransferred(OwnershipTransferred { previous_owner, new_owner }),
                );
        }
    }

    #[generate_trait]
    impl InternalImpl of InternalTrait {
        fn assert_only_owner(self: @ContractState) {
            assert(get_caller_address() == self.owner.read(), 'only owner');
        }

        fn assert_not_paused(self: @ContractState) {
            assert(!self.paused.read(), 'vault is paused');
        }
    }
}

#[cfg(test)]
mod tests;
