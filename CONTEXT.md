# Harmony

A shared app for college roommates to divide chores, plan around each other, and keep the apartment running without drama.

## Language

### People and places

**Household**:
One shared apartment and everything its roommates track together. Roommates join one with an invite code.
_Avoid_: House, Apartment, Home (Home is a screen, not a thing)

**Roommate**:
A person's place in a household: who they are to the other people living there. A person is a roommate of at most one household at a time, and can leave it to join another.
_Avoid_: Member, User, Housemate, Account

**Invite code**:
The one code that belongs to a household, which a person enters to join it.
_Avoid_: Join code, Password, Link

**Former roommate**:
Someone who has left a household but still appears in its past: the chores they finished, the bills they shared and anything they still owe or are owed.
_Avoid_: Ex-roommate, Deleted user, Inactive member

**Profile**:
A person's own details that stay with them from one household to the next, such as their name, initials and notification settings.
_Avoid_: Account, Settings, User

### Chores

**Chore**:
A one-off job with a due date and one owner, done once and then finished. It can be private.
_Avoid_: Task, Duty, To-do

**Private chore**:
A chore only its owner can see, who is always the roommate who created it. It never counts toward home health or complaints. Every other chore is **shared**.
_Avoid_: Personal chore, Hidden chore

**Chore wheel**:
The household's rotating set of slices. On each turn, every slice moves to the next roommate.
_Avoid_: Rotation, Schedule

**Slice**:
A group of wheel chores that one roommate owns for a turn, such as Kitchen or Bathroom.
_Avoid_: Pack, Segment, Zone

**Wheel chore**:
A recurring job that belongs to a slice. Whoever owns the slice checks it off once per turn.
_Avoid_: Template, Recurring chore, Duty

**Turn**:
One period of the chore wheel (a day, week or month) between two moves of the slices.
_Avoid_: Cycle, Round, Rotation

**Wheel change**:
A suggested edit to the chore wheel: adding or removing a wheel chore, or changing how often it turns. It only takes effect when every current roommate agrees.
_Avoid_: Proposal, Request, Motion

**Vote**:
One roommate's yes or no on a wheel change.
_Avoid_: Approval, Ballot

**Complaint**:
An anonymous note to the household that a shared chore or wheel chore was missed. Nobody but its author can know who wrote it, and anyone can mark it **resolved**.
_Avoid_: Report, Flag, Callout

### Money

**Bill**:
An expense one roommate paid up front, split between roommates.
_Avoid_: Payment, Expense, Charge

**Payer**:
The roommate who paid a bill up front and is owed the other shares.
_Avoid_: Owner, Creditor

**Share**:
One roommate's part of a bill. The payer has one too, so a bill's shares always add up to its total.
_Avoid_: Split, Portion, Debt

**Settled**:
A share that has been paid back to the payer (the payer's own share starts settled). The opposite is unsettled.
_Avoid_: Paid, Cleared, Done

### Supplies

**Supply**:
Something the household shares and needs to restock, food included. Running out again means a new supply on the list.
_Avoid_: Grocery, Item, Shopping, Product

**Needed**:
A supply nobody has bought yet. Once someone buys it, it's **bought** and moves to the history.
_Avoid_: Low, Missing, Out

**Buyer**:
The roommate who buys a supply. It can be picked ahead of time or left empty, and whoever taps "I bought it" becomes the buyer.
_Avoid_: Assignee, Owner, Shopper

### Calendar

**Event**:
A plan on the shared calendar, with a creator and invited roommates. Events may overlap each other, and an event can also reserve a room.
_Avoid_: Plan, Meeting, Appointment

**Reservation**:
One roommate's claim on a shared room for a span of time. Two reservations for the same room can never overlap.
_Avoid_: Slot, Booking, Hold

**Invite**:
A roommate being asked to an event. Their answer, yes or no, is their **RSVP**.
_Avoid_: Attendee, Guest, Participant

**Time change**:
A request to an event's creator to move the event to a new time. The creator accepts or declines it.
_Avoid_: Proposal, Move request, Reschedule

**Takeover**:
A request to a roommate to hand over their reservation. If they accept, the reservation becomes the requester's at the same time.
_Avoid_: Swap, Trade, Move request

**Room**:
A shared space in the apartment that chores belong to and that can be reserved, such as the kitchen, living room or bathroom.
_Avoid_: Space, Area

### Home

**Home health**:
How well the household is keeping up right now, judged from late shared chores, wheel chores missed last turn and overdue unsettled shares.
_Avoid_: Score, Status, Health bar

**Zone**:
The band home health falls into: Needs love, Getting there or Thriving.
_Avoid_: Level, Tier, Grade

**Pip**:
The household's mascot, whose mood shows the current zone.
_Avoid_: Avatar, Pet, Character
