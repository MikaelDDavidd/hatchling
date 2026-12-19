/// The daily window in which sounds stay off. Times are minutes after midnight.
public enum QuietHours {
    /// The end is not part of the window, and a window may cross midnight. Equal start and end
    /// is an empty window, not a whole day of silence.
    public static func contains(minute: Int, start: Int, end: Int) -> Bool {
        if start <= end { return minute >= start && minute < end }
        return minute >= start || minute < end
    }
}
