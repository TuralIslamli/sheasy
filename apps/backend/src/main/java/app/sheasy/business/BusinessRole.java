package app.sheasy.business;

/** {@code business_members.role} (data-models §4). R1 creates only {@link #owner}; the others are for the salon level. */
public enum BusinessRole {
    owner, admin, staff
}
