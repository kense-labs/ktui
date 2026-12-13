//! Drawing symbols, packed pixels and box composition using ktui border rules.
pub mod merge {
    use std::sync::OnceLock;
    #[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Hash)]
    pub enum MergeStrategy {
        #[default]
        Replace,
        Exact,
        Fuzzy,
    }
    unsafe extern "C" {
        fn ktui_merge_table(out: *mut u8, capacity: i64) -> i64;
    }
    const N: usize = 128;
    static TABLE: OnceLock<Vec<u8>> = OnceLock::new();
    static GLYPHS: OnceLock<String> = OnceLock::new();
    impl MergeStrategy {
        pub fn merge<'a>(self, prev: &'a str, next: &'a str) -> &'a str {
            if self == Self::Replace {
                return next;
            }
            let table = TABLE.get_or_init(|| {
                let mut data = vec![0; N + 2 * N * N];
                let status = crate::with_runtime(|| {
                    // The bridge fills the supplied slice synchronously on the runtime thread.
                    unsafe { ktui_merge_table(data.as_mut_ptr(), data.len() as i64) }
                });
                assert_eq!(status, 0);
                data
            });
            let index = |s: &str| {
                let mut chars = s.chars();
                let i = (chars.next()? as usize).checked_sub(0x2500)?;
                (chars.next().is_none() && i < N && table[i] != 0).then_some(i)
            };
            let Some(b) = index(next) else { return next };
            let Some(a) = index(prev) else { return prev };
            let offset =
                3 * usize::from(table[N + (usize::from(self == Self::Fuzzy) * N + a) * N + b]);
            let glyphs = GLYPHS.get_or_init(|| ('─'..='╿').collect());
            &glyphs[offset..offset + 3]
        }
    }
}
pub mod border;
pub mod line;
pub mod shade {
    pub const EMPTY: &str = " ";
    pub const LIGHT: &str = "░";
    pub const MEDIUM: &str = "▒";
    pub const DARK: &str = "▓";
    pub const FULL: &str = "█";
}

pub mod pixel {
    include!(concat!(env!("OUT_DIR"), "/pixels.rs"));
}
pub mod braille {
    pub const BRAILLE: [char; 256] = {
        let mut table = [' '; 256];
        let mut i = 0;
        while i < 256 {
            let mut mask = 0;
            let mut k = 0;
            while k < 8 {
                mask |= ((i >> k) & 1) << [0, 3, 1, 4, 2, 5, 6, 7][k];
                k += 1;
            }
            table[i] = char::from_u32(0x2800 + mask as u32).unwrap();
            i += 1;
        }
        table
    };
}
pub mod marker {
    pub const DOT: &str = "•";
    #[derive(
        Debug, Default, strum::Display, strum::EnumString, Clone, Copy, Eq, PartialEq, Hash,
    )]
    #[non_exhaustive]
    pub enum Marker {
        #[default]
        Dot,
        Block,
        Bar,
        Braille,
        HalfBlock,
        Quadrant,
        Sextant,
        Octant,
        Custom(char),
    }
}
pub use marker::{DOT, Marker};
pub mod half_block {
    pub const UPPER: char = '▀';
    pub const LOWER: char = '▄';
    pub const FULL: char = '█';
}
pub mod scrollbar {
    use super::{block, line};
    #[derive(Debug, Clone, Default, Eq, PartialEq, Hash)]
    pub struct Set<'a> {
        pub track: &'a str,
        pub thumb: &'a str,
        pub begin: &'a str,
        pub end: &'a str,
    }
    const fn axis(track: &'static str, begin: &'static str, end: &'static str) -> Set<'static> {
        Set {
            track,
            thumb: block::FULL,
            begin,
            end,
        }
    }
    pub const VERTICAL: Set<'static> = axis(line::VERTICAL, "↑", "↓");
    pub const HORIZONTAL: Set<'static> = axis(line::HORIZONTAL, "←", "→");
    pub const DOUBLE_VERTICAL: Set<'static> = axis(line::DOUBLE_VERTICAL, "▲", "▼");
    pub const DOUBLE_HORIZONTAL: Set<'static> = axis(line::DOUBLE_HORIZONTAL, "◄", "►");
}
macro_rules! levels{
    ($($name:ident=$value:literal),*)=>{
        $(pub const $name:&str=$value;)*
        #[derive(Debug,Clone,PartialEq,Eq,Hash)]
        pub struct Set<'a>{pub full:&'a str,pub seven_eighths:&'a str,pub three_quarters:&'a str,pub five_eighths:&'a str,pub half:&'a str,pub three_eighths:&'a str,pub one_quarter:&'a str,pub one_eighth:&'a str,pub empty:&'a str}
        pub const NINE_LEVELS:Set<'static>=Set{full:FULL,seven_eighths:SEVEN_EIGHTHS,three_quarters:THREE_QUARTERS,five_eighths:FIVE_EIGHTHS,half:HALF,three_eighths:THREE_EIGHTHS,one_quarter:ONE_QUARTER,one_eighth:ONE_EIGHTH,empty:" "};
        pub const THREE_LEVELS:Set<'static>=Set{seven_eighths:FULL,three_quarters:HALF,five_eighths:HALF,three_eighths:HALF,one_quarter:HALF,one_eighth:" ",..NINE_LEVELS};
        impl Default for Set<'_>{fn default()->Self{NINE_LEVELS}}
        impl<'a> Set<'a>{pub(crate) fn at(&self,ticks:usize)->&'a str{
            [self.empty,self.one_eighth,self.one_quarter,self.three_eighths,self.half,self.five_eighths,self.three_quarters,self.seven_eighths,self.full][ticks]
        }}
    }
}
pub mod bar {
    levels!(
        FULL = "█",
        SEVEN_EIGHTHS = "▇",
        THREE_QUARTERS = "▆",
        FIVE_EIGHTHS = "▅",
        HALF = "▄",
        THREE_EIGHTHS = "▃",
        ONE_QUARTER = "▂",
        ONE_EIGHTH = "▁"
    );
}
pub mod block {
    levels!(
        FULL = "█",
        SEVEN_EIGHTHS = "▉",
        THREE_QUARTERS = "▊",
        FIVE_EIGHTHS = "▋",
        HALF = "▌",
        THREE_EIGHTHS = "▍",
        ONE_QUARTER = "▎",
        ONE_EIGHTH = "▏"
    );
}
