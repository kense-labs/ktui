// From ratatui/examples/apps/flex. See RATATUI-LICENSE.txt.
namespace flex_data;
import ktui from "..";
let DESCRIPTIONS = [
    "Min(u16) takes any excess space always",
    "Fill(u16) takes any excess space always",
    "Here's all constraints in one line",
    "",
    "",
    "",
    "Min grows always but also allows Fill to grow",
    "In `Legacy`, the last constraint of lowest priority takes excess space",
    "",
    "A lowest priority constraint will be broken before a high priority constraint",
    "`Length` is higher priority than `Percentage`",
    "`Min/Max` is higher priority than `Length`",
    "",
    "`Length` is higher priority than `Min/Max`",
    "",
    "Fill is the lowest priority and will fill any excess space",
    "Fill can be used to scale proportionally with other Fill blocks",
    "",
    "Legacy will stretch the last lowest priority constraint\nStretch will only stretch equal weighted constraints",
    "",
    "`Fill(u16)` fills up excess space, but is lower priority to spacers.\ni.e. Fill will only have widths in Flex::Stretch and Flex::Legacy",
    "",
    "When not using `Flex::Stretch` or `Flex::Legacy`,\n`Min(u16)` and `Max(u16)` collapse to their lowest values",
    "",
    "",
    "",
    "`Fill(1)` can be to scale with respect to other `Fill(2)`",
    "",
    "`Fill(0)` collapses if there are other non-zero `Fill(_)`\nconstraints. e.g. `[Fill(0), Fill(0), Fill(1)]`:",
];
fn constraints(i: i64) -> ktui::Constraint[>..] {
    var out: ktui::Constraint[>..] = [];
    match i {
        0 => {
            out.push(ktui::length(10));
            out.push(ktui::constraint_min(10));
            out.push(ktui::constraint_max(10));
            out.push(ktui::percentage(10));
            out.push(ktui::ratio(1, 10));
        },
        1 => {
            out.push(ktui::length(20));
            out.push(ktui::percentage(20));
            out.push(ktui::ratio(1, 5));
            out.push(ktui::fill(1));
        },
        2 => {
            out.push(ktui::length(10));
            out.push(ktui::constraint_min(10));
            out.push(ktui::constraint_max(10));
            out.push(ktui::percentage(10));
            out.push(ktui::ratio(1, 10));
            out.push(ktui::fill(1));
        },
        3 => {
            out.push(ktui::constraint_max(50));
            out.push(ktui::constraint_min(50));
        },
        4 => {
            out.push(ktui::constraint_max(20));
            out.push(ktui::length(10));
        },
        5 => {
            out.push(ktui::constraint_max(20));
            out.push(ktui::length(10));
        },
        6 => {
            out.push(ktui::percentage(50));
            out.push(ktui::fill(1));
            out.push(ktui::fill(2));
            out.push(ktui::constraint_min(50));
        },
        7 => {
            out.push(ktui::length(20));
            out.push(ktui::length(20));
            out.push(ktui::percentage(20));
        },
        8 => {
            out.push(ktui::length(20));
            out.push(ktui::percentage(20));
            out.push(ktui::length(20));
        },
        9 => {
            out.push(ktui::ratio(1, 4));
            out.push(ktui::percentage(20));
        },
        10 => {
            out.push(ktui::percentage(20));
            out.push(ktui::length(10));
        },
        11 => {
            out.push(ktui::length(10));
            out.push(ktui::constraint_max(20));
        },
        12 => {
            out.push(ktui::length(100));
            out.push(ktui::constraint_min(20));
        },
        13 => {
            out.push(ktui::constraint_max(20));
            out.push(ktui::length(10));
        },
        14 => {
            out.push(ktui::constraint_min(20));
            out.push(ktui::length(90));
        },
        15 => {
            out.push(ktui::fill(1));
            out.push(ktui::ratio(1, 4));
        },
        16 => {
            out.push(ktui::fill(1));
            out.push(ktui::percentage(20));
            out.push(ktui::fill(2));
        },
        17 => {
            out.push(ktui::ratio(1, 3));
            out.push(ktui::percentage(20));
            out.push(ktui::ratio(2, 3));
        },
        18 => {
            out.push(ktui::length(20));
            out.push(ktui::length(15));
        },
        19 => {
            out.push(ktui::percentage(20));
            out.push(ktui::length(15));
        },
        20 => {
            out.push(ktui::fill(1));
            out.push(ktui::fill(1));
        },
        21 => {
            out.push(ktui::length(20));
            out.push(ktui::length(20));
        },
        22 => {
            out.push(ktui::constraint_min(20));
            out.push(ktui::constraint_max(20));
        },
        23 => {
            out.push(ktui::constraint_max(20));
        },
        24 => {
            out.push(ktui::constraint_min(20));
            out.push(ktui::constraint_max(20));
            out.push(ktui::length(20));
            out.push(ktui::length(20));
        },
        25 => {
            out.push(ktui::fill(0));
            out.push(ktui::fill(0));
        },
        26 => {
            out.push(ktui::fill(1));
            out.push(ktui::fill(2));
        },
        27 => {
            out.push(ktui::fill(1));
            out.push(ktui::constraint_min(10));
            out.push(ktui::constraint_max(10));
            out.push(ktui::fill(2));
        },
        28 => {
            out.push(ktui::fill(0));
            out.push(ktui::fill(0));
            out.push(ktui::fill(1));
        },
        _ => assert(false),
    }
    return out;
}
