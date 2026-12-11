#!/bin/sh
# Builds ./auction-lister from main.swift
cd "$(dirname "$0")" && swiftc -O main.swift -o auction-lister && echo "Built auction-lister"
