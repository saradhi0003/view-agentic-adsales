# What do I do when a CTV price is rejected for the floor?

> **Fictitious – for demo.** View is a fictional ad-supported streaming, CTV and digital news publisher. Every policy, role and rule here is invented for an Agentforce demo.

**Question:** A CTV line was rejected as below the floor. Why, and what next?

**Answer:**
- CTV Impressions (CPM) lists at $42.00. The floor net CPM is $33.60, which is 20% off.
- A discount over 20% puts the net CPM under $33.60, so the line is rejected and is not bookable. Example: 21% off is $33.18.
- Exactly 20% off is $33.60, which is on the floor; it is allowed only after **View Discount 15 Plus** approval, because it is 15% or more.

**What to offer instead:**
- Counter at $33.60 net CPM, subject to approval.
- Add value: longer flight, the CTV Always-On Bundle, or measurement such as the Attribution Dashboard License.

**Systems:** the CPQ "Floor CPM CTV" price rule caps the discount at 20%; the Revenue Cloud validation rule blocks CTV lines over 20% discount or under $33.60; the pricing service and MCP server reject below-floor lines.
