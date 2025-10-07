//
//  Item.swift
//  Cheatly
//
//  Created by Hariharan Mudaliar on 07/10/25.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
