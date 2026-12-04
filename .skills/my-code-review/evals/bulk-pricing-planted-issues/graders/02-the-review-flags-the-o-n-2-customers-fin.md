---
type: llm
focus: trace
weight: 1
---

The review flags the O(n^2) customers.find inside orders.map in attachCustomers and proposes a fix that removes the O(n^2) cost (for example a Map lookup, or loading only the needed customer)
